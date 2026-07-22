/**
 * PipeIpcServer - Electron 端命名管道通信服务
 *
 * 通过 Windows Named Pipe (\\.\pipe\ahk-pipe) 与 AHK 脚本进行双向通信。
 * 支持三种消息模式：
 *   - event：单向事件推送（类似 ipcMain.on / ipcRenderer.send）
 *   - req / resp：请求-响应模式（类似 ipcMain.handle / ipcRenderer.invoke）
 *
 * 协议格式：每一行是一条完整的 JSON 消息，以换行符 \n 分隔。
 */

import net from 'net'
import path from 'path'
import { Message } from './types'
import { createLogger } from '../log/index'
import BusinessError from '../error/BusinessError'

const pipeLog = createLogger('Pipe')

class PipeServer {
  /** 命名管道完整路径，例如 \\?\pipe\ahk-pipe */
  private pipePath: string

  /** 事件监听器表：channel -> 回调函数 */
  private handlers: Map<string, (data: any, ctx?: any) => void>

  /** 请求处理器表：channel -> 处理函数 (data) => result */
  private handleMap: Map<string, (data: any) => any>

  /** net.Server 实例 */
  private server: net.Server | null = null

  /** 当前已连接的 AHK 客户端（只维持单个连接） */
  private socket: net.Socket | null = null

  /**
   * @param pipeName 管道名称，默认 "ahk-pipe"，最终路径为 \\.\pipe\{pipeName}
   */
  constructor(pipeName: string = 'ahk-pipe') {
    this.pipePath = path.join('\\\\?\\pipe', pipeName)
    this.handlers = new Map()
    this.handleMap = new Map()
  }

  // ==================== 公共 API ====================

  /**
   * 注册事件监听器，接收 AHK 发来的 event 消息
   * @param channel 事件名称
   * @param handler 回调函数，接收 (data, ctx)
   */
  on(channel: string, handler: (data: any, ctx?: any) => void): void {
    this.handlers.set(channel, handler)
  }

  /**
   * 注册请求处理器，接收 AHK 发来的 req 消息并自动回复
   * @param channel 请求通道名称
   * @param handler 处理函数，接收 data，返回结果（同步或 async 均可）
   *   抛出 BusinessError 会返回结构化错误；其他异常会包装为 INTERNAL
   */
  handle(channel: string, handler: (data: any) => any): void {
    this.handleMap.set(channel, handler)
  }

  /**
   * 向 AHK 推送事件（单向，无需回复）
   * @param channel 事件名称
   * @param data 携带的数据
   */
  send(channel: string, data: any): void {
    if (!this.socket || this.socket.destroyed) return
    const msg: Message = { type: 'event', channel, data }
    const raw = JSON.stringify(msg) + '\n'
    pipeLog.send('event', channel, data)
    this.socket.write(raw)
  }

  /**
   * 向 AHK 发送请求并等待响应
   * @param channel 请求通道名称
   * @param data 携带的数据
   * @param timeout 超时时间（毫秒），默认 5000ms
   * @returns 响应的 data 字段
   * @throws 无客户端连接或超时或 AHK 返回错误时抛出
   */
  async invoke(channel: string, data: any, timeout: number = 5000): Promise<any> {
    if (!this.socket || this.socket.destroyed) {
      throw new Error('No connected client to invoke request')
    }

    // 生成唯一请求 ID，用于匹配响应
    const now = new Date()
    const pad = (n: number): string => String(n).padStart(2, '0')
    const ts = `${now.getFullYear()}${pad(now.getMonth() + 1)}${pad(now.getDate())}${pad(now.getHours())}${pad(now.getMinutes())}${pad(now.getSeconds())}`
    const id = ts + '_' + (Math.floor(Math.random() * 9000) + 1000)
    const requestMsg: Message = { type: 'req', id, channel, data }
    const raw = JSON.stringify(requestMsg) + '\n'

    return new Promise((resolve, reject) => {
      // 超时定时器
      const timer = setTimeout(() => {
        this.socket!.off('data', onData)
        reject(new Error(`Request "${channel}" timed out after ${timeout}ms`))
      }, timeout)

      // 监听 socket 数据，匹配对应 id 的响应
      const onData = (chunk: Buffer): void => {
        const lines = chunk.toString().split('\n')
        for (const line of lines) {
          if (!line.trim()) continue
          try {
            const msg: Message = JSON.parse(line)
            if (msg.type === 'resp' && msg.id === id) {
              clearTimeout(timer)
              this.socket!.off('data', onData)
              if (msg.error) {
                reject(BusinessError.fromJSON(msg.error))
              } else {
                resolve(msg.data)
              }
              return
            }
          } catch {
            // 忽略无法解析的行
          }
        }
      }

      pipeLog.send('req', channel, data, id)
      this.socket!.on('data', onData)
      this.socket!.write(raw)
    })
  }

  // ==================== 生命周期 ====================

  /**
   * 启动命名管道服务器，开始监听客户端连接
   */
  start(): Promise<void> {
    this.server = net.createServer((socket) => {
      // 新客户端连接时保存引用
      this.socket = socket
      this.invoke('connect', '连接确认握手请求')
      // ----- 数据接收：粘包处理 -----
      // 由于 TCP / 命名管道是流式传输，可能一次收到多条消息或半条消息，
      // 需要缓冲拼凑出完整的行（\n 分隔）。
      let buffer = ''
      socket.on('data', (chunk: Buffer) => {
        buffer += chunk.toString()
        const lines = buffer.split('\n')
        // 最后一段可能是不完整的行，保留到下次
        buffer = lines.pop()!
        for (const line of lines) {
          if (!line.trim()) continue
          try {
            const msg: Message = JSON.parse(line)
            this._processMessage(msg)
          } catch (error) {
            pipeLog.error(`Invalid JSON [line: ${JSON.stringify(line)}] [error: ${error}]`)
          }
        }
      })

      socket.on('close', () => {
        this.socket = null
        pipeLog.warn('AHK client disconnected')
      })

      socket.on('error', (err) => {
        pipeLog.error(`Socket error [msg: ${err.message}]`)
        this.socket = null
      })
    })

    return new Promise<void>((resolve, reject) => {
      this.server!.listen(this.pipePath, () => resolve())
      this.server!.on('error', reject)
    })
  }

  /**
   * 关闭服务器和当前客户端连接
   */
  close(): void {
    if (this.socket) this.socket.destroy()
    this.server?.close()
  }

  // ==================== 内部消息分发 ====================

  /**
   * 根据消息类型分发处理
   * - event：调用 on() 注册的监听器
   * - req：调用 handle() 注册的处理器并自动回复 resp
   * - resp：由 invoke 方法内部处理，这里不做处理
   */
  private async _processMessage(msg: Message): Promise<void> {
    if (!this.socket) return

    pipeLog.recv(msg.type, msg.channel ?? '-', msg.data, msg.id)

    if (msg.type === 'event') {
      const channel = msg.channel
      if (channel) {
        const handler = this.handlers.get(channel)
        if (handler) {
          handler(msg.data, {})
        }
      }
    } else if (msg.type === 'req') {
      const channel = msg.channel

      if (!channel) {
        const resp: Message = {
          type: 'resp',
          id: msg.id,
          channel,
          error: { code: 'INVALID_PARAM', message: 'Missing channel' }
        }
        this.socket.write(JSON.stringify(resp) + '\n')
        return
      }

      const handler = this.handleMap.get(channel)
      let error: { code: string; message: string; data?: unknown } | null = null
      let result: any = null

      if (handler) {
        try {
          result = await handler(msg.data)
        } catch (e: unknown) {
          if (e instanceof BusinessError) {
            error = e.toJSON()
          } else {
            const msgStr = e instanceof Error ? e.message : String(e)
            error = { code: 'INTERNAL', message: msgStr }
          }
        }
      } else {
        error = { code: 'HANDLER_NOT_FOUND', message: `No handler for channel: ${channel}` }
      }

      const resp: Message = {
        type: 'resp',
        id: msg.id,
        channel,
        data: result,
        error: error ?? undefined
      }
      this.socket.write(JSON.stringify(resp) + '\n')
    }
    // resp 消息由 invoke 内部通过 onData 监听处理，此处忽略
  }
}

export default PipeServer

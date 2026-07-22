/**
 * 统一日志工具 Logger
 *
 * 功能：
 * - 支持 DEBUG / INFO / WARN / ERROR 四个级别
 * - 控制台彩色输出，不同级别不同颜色
 * - 时间戳 + 标签，定位日志来源
 * - 生产环境自动过滤 DEBUG 日志
 * - 额外提供 send / recv 方法，用于双向通信日志，自动加 → / ← 箭头
 *
 * 使用方式：
 *   import logger from '../log'
 *   logger.info('App 启动')
 *   logger.error('连接失败', err)
 *   logger.send('req', 'connect', { msg: 'hello' }, 'id123')
 *   logger.recv('resp', 'connect', { msg: 'ok' }, 'id123')
 *
 *   import { createLogger } from '../log'
 *   const dbLog = createLogger('Database')
 *   dbLog.warn('磁盘不足')
 */

import { LogLevel, MsgType } from './types'

/** 级别对应的输出标签（右对齐到 5 字符） */
const LogLabel: Record<LogLevel, string> = {
  [LogLevel.DEBUG]: 'DEBUG',
  [LogLevel.INFO]: 'INFO ',
  [LogLevel.WARN]: 'WARN ',
  [LogLevel.ERROR]: 'ERROR'
}

/** 级别对应的终端颜色代码（ANSI） */
const LogColor: Record<LogLevel, string> = {
  [LogLevel.DEBUG]: '\x1b[90m', // 灰色
  [LogLevel.INFO]: '\x1b[36m', // 青色
  [LogLevel.WARN]: '\x1b[33m', // 黄色
  [LogLevel.ERROR]: '\x1b[31m' // 红色
}

/** ANSI 重置码 */
const RESET = '\x1b[0m'

/** ANSI 加粗码 */
const BOLD = '\x1b[1m'

/**
 * 当前运行级别，低于此级别的日志不会输出
 * 生产环境只输出 INFO 及以上，开发环境全部输出
 */
const currentLevel: LogLevel =
  process.env.NODE_ENV === 'production' ? LogLevel.INFO : LogLevel.DEBUG

/** 返回格式化的时间戳字符串：YYYY-MM-DD HH:mm:ss */
function timestamp(): string {
  const d = new Date()
  const pad = (n: number): string => String(n).padStart(2, '0')
  return `${d.getFullYear()}-${pad(d.getMonth() + 1)}-${pad(d.getDate())} ${pad(d.getHours())}:${pad(d.getMinutes())}:${pad(d.getSeconds())}`
}

/**
 * 将附加数据转为可读字符串
 * - undefined / null → 空字符串
 * - 字符串 → 原样
 * - 对象 → JSON.stringify
 * - 其他 → String()
 */
function friendly(data: any): string {
  if (typeof data === 'string') return data
  if (data === undefined) return 'undefined'
  if (data === null) return 'null'
  try {
    return JSON.stringify(data)
  } catch {
    return String(data)
  }
}

class Logger {
  /** 日志标签，用于标识日志来源，例如 "App"、"Pipe"、"Database" */
  private tag: string

  /**
   * @param tag 日志标签，默认为 "App"
   */
  constructor(tag: string = 'App') {
    this.tag = tag
  }

  /**
   * 核心输出方法
   * 组装时间戳、级别、标签、消息、附加数据，按级别输出到对应 console 方法
   *
   * @param level 日志级别
   * @param msg   日志消息
   * @param data  附加数据（可选），自动序列化
   */
  private print(level: LogLevel, msg: string): void {
    if (level < currentLevel) return

    const time = timestamp()
    const color = LogColor[level]
    const label = LogLabel[level]
    const line = `${color}${BOLD}[${time}]${RESET}--${color}[${label}]${RESET}--[${this.tag}]--${msg}`

    // ERROR 用 console.error，WARN 用 console.warn，其余用 console.log
    switch (level) {
      case LogLevel.ERROR:
        console.error(line)
        break
      case LogLevel.WARN:
        console.warn(line)
        break
      default:
        console.log(line)
    }
  }

  info(msg: string): void {
    this.print(LogLevel.INFO, msg)
  }

  warn(msg: string): void {
    this.print(LogLevel.WARN, msg)
  }

  error(msg: string): void {
    this.print(LogLevel.ERROR, msg)
  }

  debug(msg: string): void {
    this.print(LogLevel.DEBUG, msg)
  }

  send(type: MsgType, channel: string, data?: any, id?: string): void {
    this._comm('Electron', 'AHK', type, channel, data, id)
  }

  recv(type: MsgType, channel: string, data?: any, id?: string): void {
    this._comm('AHK', 'Electron', type, channel, data, id)
  }

  private _comm(
    from: string,
    to: string,
    type: MsgType,
    channel: string,
    data?: any,
    id?: string
  ): void {
    let msg = `[${from} → ${to}]`
    if (id) msg += `--#[${id}]`
    msg += `--{${type}}--@ ${channel}`
    if (data !== undefined) msg += `--[${from}: ==>    ${friendly(data)}`
    this.debug(msg)
  }
}

/** 默认 Logger 实例，标签为 "App" */
const logger = new Logger('App')

/**
 * 创建指定标签的 Logger 实例
 * 用于不同模块隔离日志，例如：
 *   const pipeLog = createLogger('Pipe')
 *   const dbLog   = createLogger('Database')
 *
 * @param tag 标签名称
 * @returns Logger 实例
 */
export function createLogger(tag: string): Logger {
  return new Logger(tag)
}

export default logger

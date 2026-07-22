import { app } from 'electron'
import logger from '../log'

class GlobalErrorHandler {
  private static _registered = false

  static register(): void {
    if (this._registered) return
    this._registered = true

    process.on('uncaughtException', (err: Error) => {
      logger.error(`未捕获异常: ${err.message}`)
      logger.error(err.stack || '')
    })

    process.on('unhandledRejection', (reason: unknown) => {
      const msg = reason instanceof Error ? `${reason.message}\n${reason.stack}` : String(reason)
      logger.error(`未处理的 Promise 拒绝: ${msg}`)
    })

    app.on('child-process-gone', (_event, details) => {
      logger.warn(
        `子进程异常: type=${details.type} reason=${details.reason} exitCode=${details.exitCode}`
      )
    })

    app.on('web-contents-created', (_event, contents) => {
      contents.on('render-process-gone', (_event, details) => {
        logger.error(`渲染进程崩溃: reason=${details.reason} exitCode=${details.exitCode}`)
      })
    })
  }
}

export default GlobalErrorHandler

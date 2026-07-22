/**
 * 日志级别枚举
 * DEBUG 最详细，ERROR 最严重
 */
export enum LogLevel {
  DEBUG = 0,
  INFO = 1,
  WARN = 2,
  ERROR = 3
}

/** 通信消息类型 */
export type MsgType = 'req' | 'resp' | 'event'

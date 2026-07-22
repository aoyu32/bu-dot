export interface Message {
  type: 'req' | 'resp' | 'event'
  id?: string
  channel?: string
  data?: any
  error?: { code: string; message: string; data?: unknown }
}

export interface Message {
  type: 'req' | 'resp' | 'event'
  id?: number | string
  channel?: string
  data?: any
}

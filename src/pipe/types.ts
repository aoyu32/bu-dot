export interface Message {
  type: 'req' | 'resp' | 'event'
  id?: string
  channel?: string
  data?: any
}

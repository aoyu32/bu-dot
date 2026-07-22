import { ErrorCode } from './codes'

class BusinessError extends Error {
  readonly code: string
  readonly data?: unknown

  constructor(code: string, message: string, data?: unknown) {
    super(message)
    this.name = 'BusinessError'
    this.code = code
    this.data = data
  }

  toJSON(): { code: string; message: string; data?: unknown } {
    const obj: { code: string; message: string; data?: unknown } = {
      code: this.code,
      message: this.message
    }
    if (this.data !== undefined) obj.data = this.data
    return obj
  }

  static fromJSON(json: { code: string; message: string; data?: unknown }): BusinessError {
    return new BusinessError(json.code, json.message, json.data)
  }

  static notFound(message = 'Resource not found', data?: unknown): BusinessError {
    return new BusinessError(ErrorCode.NOT_FOUND, message, data)
  }

  static invalidParam(message = 'Invalid parameter', data?: unknown): BusinessError {
    return new BusinessError(ErrorCode.INVALID_PARAM, message, data)
  }

  static permissionDenied(message = 'Permission denied', data?: unknown): BusinessError {
    return new BusinessError(ErrorCode.PERMISSION_DENIED, message, data)
  }

  static timeout(message = 'Operation timed out', data?: unknown): BusinessError {
    return new BusinessError(ErrorCode.TIMEOUT, message, data)
  }

  static duplicate(message = 'Resource already exists', data?: unknown): BusinessError {
    return new BusinessError(ErrorCode.DUPLICATE, message, data)
  }
}

export default BusinessError

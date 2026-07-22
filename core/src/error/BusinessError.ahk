#Requires AutoHotkey v2.0
#Include codes.ahk

class BusinessError {
    code := ""
    message := ""
    data := ""

    __New(code, message, data?) {
        this.code := code
        this.message := message
        if IsSet(data)
            this.data := data
    }

    ToMap() {
        m := Map()
        m["code"] := this.code
        m["message"] := this.message
        if this.data != ""
            m["data"] := this.data
        return m
    }

    static FromMap(mapObj) {
        code := mapObj.Has("code") ? mapObj["code"] : ""
        message := mapObj.Has("message") ? mapObj["message"] : ""
        data := mapObj.Has("data") ? mapObj["data"] : unset
        return BusinessError(code, message, data?)
    }

    static NotFound(message := "Resource not found", data?) {
        return BusinessError(ErrorCode.NOT_FOUND, message, data?)
    }

    static InvalidParam(message := "Invalid parameter", data?) {
        return BusinessError(ErrorCode.INVALID_PARAM, message, data?)
    }

    static PermissionDenied(message := "Permission denied", data?) {
        return BusinessError(ErrorCode.PERMISSION_DENIED, message, data?)
    }

    static Timeout(message := "Operation timed out", data?) {
        return BusinessError(ErrorCode.TIMEOUT, message, data?)
    }

    static Duplicate(message := "Resource already exists", data?) {
        return BusinessError(ErrorCode.DUPLICATE, message, data?)
    }
}

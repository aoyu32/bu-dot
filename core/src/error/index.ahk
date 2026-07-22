#Requires AutoHotkey v2.0
#Include ../log/index.ahk

class GlobalErrorHandler {
    static _registered := false

    static Register() {
        if this._registered
            return
        this._registered := true
        OnError((exception, mode) => this._OnError(exception, mode))
    }

    static _OnError(exception, mode) {
        msg := ""
        if exception.HasOwnProp("message") && exception.message != ""
            msg := exception.message
        else if exception.HasOwnProp("Message") && exception.Message != ""
            msg := exception.Message
        else
            msg := String(exception)
        Logger.error("异常: " . msg)
        stack := ""
        try stack := exception.Stack
        if stack != ""
            Logger.error("栈: " . stack)
        return true
    }
}

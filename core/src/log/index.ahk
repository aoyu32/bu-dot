#Requires AutoHotkey v2.0

#Include ../../lib/JSON.ahk

; ==================== 日志级别常量 ====================

class LogLevel {
    static DEBUG := 0
    static INFO  := 1
    static WARN  := 2
    static ERROR := 3
}

; 级别 → 输出标签
LogLabel := Map(
    LogLevel.DEBUG, "DEBUG",
    LogLevel.INFO,  "INFO ",
    LogLevel.WARN,  "WARN ",
    LogLevel.ERROR, "ERROR"
)

; ==================== Logger 类 ====================

class Logger {
    ; 当前模块标签，如 "App"、"Pipe"
    static tag := "App"

    ; ==================== 内部方法 ====================

    static _timestamp() {
        return FormatTime(, "yyyy-MM-dd HH:mm:ss")
    }

    static _friendly(data) {
        if data is String
            return data
        if data = ""
            return ""
        try
            return JSON.Dump(data)
        catch
            return String(data)
    }

    static _print(level, msg) {
        time := this._timestamp()
        label := LogLabel[level]
        line := time . "--[" . label . "]--[" . this.tag . "]--" . msg
        OutputDebug(line)
    }

    ; ==================== 通用日志方法 ====================

    static info(msg) {
        this._print(LogLevel.INFO, msg)
    }

    static warn(msg) {
        this._print(LogLevel.WARN, msg)
    }

    static error(msg) {
        this._print(LogLevel.ERROR, msg)
    }

    static debug(msg) {
        this._print(LogLevel.DEBUG, msg)
    }

    ; ==================== 通信日志方法 ====================

    static send(type, channel, data := "", id := "") {
        this._comm("AHK", "Electron", type, channel, data, id)
    }

    static recv(type, channel, data := "", id := "") {
        this._comm("Electron", "AHK", type, channel, data, id)
    }

    static _comm(from, to, type, channel, data, id) {
        msg := "[" . from . " → " . to . "]"
        if id != ""
            msg .= "--#[" . id . "]"
        msg .= "--{" . type . "}--@ " . channel
        if data != ""
            msg .= "--[" . from . ": ==>    " . this._friendly(data)
        this.debug(msg)
    }
}

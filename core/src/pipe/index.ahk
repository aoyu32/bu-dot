#Requires AutoHotkey v2.0

#Include ../../lib/JSON.ahk
#Include ../message/Message.ahk
#Include ../error/BusinessError.ahk

/**
 * PipeClient - AHK 命名管道客户端
 * 
 * 用于与 Electron 主进程的 PipeIpcServer 进行双向通信。
 * 支持三种消息模式：event（事件）、req（请求）、resp（响应）。
 * 使用非阻塞读取 + SetTimer 实现异步通信，不会冻结 AHK 界面。
 */
class PipeClient {

    ; ==================== 实例属性 ====================
    hPipe := 0                  ; 命名管道句柄，由 Win32 CreateFile 返回，0 表示未连接
    pipeName := ""              ; 管道名称（不含 "\\.\pipe\" 前缀），例如 "ahk-pipe"
    listeners := Map()          ; 事件监听器表：channel -> [回调函数1, 回调函数2, ...]
    handlers := Map()           ; 请求处理器表：channel -> 处理函数 (data) => result
    pendingRequests := Map()    ; 等待响应的请求表：id -> { result, error, done }
    buffer := ""                ; 接收缓冲区，用于拼凑未完整的行（网络数据可能分片到达）
    readTimer := ""             ; 保存 SetTimer 绑定的函数对象，用于异步读取循环

    /**
     * 构造函数：连接命名管道并启动异步读取
     * 
     * @param pipeName 管道名称，必须与 Electron 服务器端完全一致
     */
    __New(pipeName := "ahk-pipe") {
        this.pipeName := pipeName
        this._connect()         ; 立即尝试连接服务器
        ; 启动定时器，每隔 10ms 自动调用 _readLoop 检查管道数据
        this.readTimer := ObjBindMethod(this, "_readLoop")
        SetTimer(this.readTimer, 10)
    }

    ; ==================== 公共 API ====================

    /**
     * 注册事件监听器（接收 Electron 发来的 event 消息）
     * 
     * @param channel  事件名称，字符串
     * @param callback 回调函数，接收 data 参数
     */
    on(channel, callback) {
        if !this.listeners.Has(channel)
            this.listeners[channel] := []
        this.listeners[channel].Push(callback)
    }

    /**
     * 注册请求处理器（类似 Electron 的 ipcMain.handle）
     * 
     * 当收到来自 Electron 的 'req' 消息时，会调用对应的 handler 并自动返回响应。
     * 如果 handler 抛出异常，错误信息会被封装进 resp 消息的 data.error 字段。
     * 
     * @param channel 请求通道名（字符串）
     * @param handler 处理函数，接收 data 参数，返回任意可序列化的结果
     */
    handle(channel, handler) {
        this.handlers[channel] := handler
    }

    /**
     * 发送事件到 Electron（单向推送，无响应）
     * 
     * @param channel 事件名称
     * @param data    携带的数据，可选；可以是字符串、数字、Map、Array 等
     */
    send(channel, data?) {
        ; 构造一个 type="event" 的消息并立即写入管道
        msg := Message("event", channel, IsSet(data) ? data : unset)
        this._writeLine(msg.ToJson())
    }

    /**
     * 向 Electron 发送请求并同步等待响应（类似 ipcRenderer.invoke）
     * 
     * 内部通过轮询实现同步等待，因此会阻塞当前 AHK 线程，但不定时器读取。
     * 超时或收到错误响应会抛出异常。
     * 
     * @param channel 请求通道名
     * @param data    携带的数据，可选
     * @param timeout 超时毫秒数，默认 5000ms
     * @returns       响应的 data 字段（原样返回）
     * @throws BusinessError 如果 Electron 返回结构化错误
     */
    invoke(channel, data?, timeout := 5000) {
        ; 构造 'req' 消息，Message 类会自动生成唯一 id
        msg := Message("req", channel, IsSet(data) ? data : unset)
        id := msg.id
        ; 在待处理表中注册一个占位对象，等待响应到来时填充
        promise := { result: "", error: "", done: false }
        this.pendingRequests[id] := promise
        this._writeLine(msg.ToJson())
        ; 轮询等待直到 done 标志被 _processLine 修改或超时
        start := A_TickCount
        while !promise.done && (A_TickCount - start) < timeout
            Sleep(10)   ; 每次暂停 10ms 释放 CPU，同时让定时器有机会运行
        ; 清理请求记录，无论是否成功
        this.pendingRequests.Delete(id)
        if !promise.done
            throw Error("Invoke timeout: " channel)
        if promise.error
            throw BusinessError.FromMap(promise.error)
        return promise.result
    }

    ; ==================== 内部方法 ====================

    /**
     * 底层连接：通过 Win32 API 打开命名管道
     * 
     * 设置非阻塞模式 (PIPE_NOWAIT) 以便在定时器中轮询而不阻塞 UI。
     * 如果连接失败（句柄无效），直接抛出异常。
     */
    _connect() {
        pipePath := "\\.\pipe\" . this.pipeName
        this.hPipe := DllCall("CreateFile"
            , "Str", pipePath
            , "UInt", 0xC0000000 ; GENERIC_READ | GENERIC_WRITE
            , "UInt", 0
            , "Ptr", 0
            , "UInt", 3          ; OPEN_EXISTING
            , "UInt", 0
            , "Ptr", 0, "Ptr")
        if (this.hPipe = -1 || this.hPipe = 0)
            throw Error("无法连接到管道: " pipePath)
        ; 设为非阻塞模式
        DllCall("SetNamedPipeHandleState"
            , "Ptr", this.hPipe
            , "UInt*", 1        ; PIPE_NOWAIT
            , "Ptr", 0, "Ptr", 0)
    }

    /**
     * 向管道写入一行完整的 JSON 消息（自动追加换行符）
     * 
     * @param jsonStr 不含换行符的 JSON 字符串
     */
    _writeLine(jsonStr) {
        full := jsonStr . "`n"
        len := StrPut(full, "UTF-8") - 1
        buf := Buffer(len, 0)
        StrPut(full, buf, len, "UTF-8")
        bytesWritten := 0
        DllCall("WriteFile", "Ptr", this.hPipe, "Ptr", buf, "UInt", len, "UInt*", &bytesWritten, "Ptr", 0)
    }

    /**
     * 定时读取循环：检查管道是否有新数据到达
     * 
     * 非阻塞读取，如果无数据则立即返回（错误码 232）。
     * 如果读取到数据，交给 _feedData 进行拼包和解析。
     * 若出现其他错误（如管道断开），尝试重连。
     */
    _readLoop() {
        if !this.hPipe
            return
        buf := Buffer(4096, 0)
        bytesRead := 0
        success := DllCall("ReadFile", "Ptr", this.hPipe, "Ptr", buf, "UInt", 4096, "UInt*", &bytesRead, "Ptr", 0)
        if success && bytesRead > 0 {
            text := StrGet(buf, bytesRead, "UTF-8")
            this._feedData(text)
        } else {
            if (A_LastError != 232 && A_LastError != 0)
                this._reconnect()
        }
    }

    /**
     * 将原始文本片段追加到缓冲区，并提取完整行进行处理
     * 
     * @param text 从管道读取到的原始文本片段（可能包含多行）
     */
    _feedData(text) {
        this.buffer .= text
        loop {
            pos := InStr(this.buffer, "`n")
            if !pos
                break
            line := SubStr(this.buffer, 1, pos - 1)
            this.buffer := SubStr(this.buffer, pos + 1)
            if line != ""
                this._processLine(line)
        }
    }

    /**
     * 处理一条完整的 JSON 消息
     * 
     * - event：调用对应 channel 的所有监听器（通过 on 注册）
     * - req：调用注册的请求处理器，并自动发送 resp 回复
     * - resp：填充 invoke 等待的 promise
     * 
     * 注意：msg.channel / msg.data / msg.id 这些属性可能处于“未设置”状态
     * （构造时用 := unset 初始化，若未被赋值则不存在该属性）。
     * 判断是否存在要用 HasOwnProp()，不能写 "X is unset"（unset 不是类型，
     * 用在 is 运算符右侧是语法错误，这正是原代码报错的原因）。
     * 
     * @param line 一行 JSON 字符串
     */
    _processLine(line) {
        try {
            obj := JSON.Load(line)
            msg := Message.FromJson(obj)
        } catch {
            return
        }

        if (msg.type == "event") {
            ; 事件消息：通知通过 on() 注册的监听器
            if msg.HasOwnProp("channel") && this.listeners.Has(msg.channel) {
                for cb in this.listeners[msg.channel]
                    cb.Call(msg.HasOwnProp("data") ? msg.data : unset)
            }
        } else if (msg.type == "req") {
            error := unset
            result := ""
            if msg.HasOwnProp("channel") && this.handlers.Has(msg.channel) {
                handler := this.handlers[msg.channel]
                try {
                    result := handler.Call(msg)
                } catch as e {
                    if e is BusinessError {
                        error := e.ToMap()
                    } else {
                        error := Map("code", "INTERNAL", "message", e.Message)
                    }
                }
            } else {
                error := Map("code", "HANDLER_NOT_FOUND", "message", "No handler for channel: " (msg.HasOwnProp("channel") ? msg.channel : "null"))
            }
            resp := Message("resp", msg.HasOwnProp("channel") ? msg.channel : unset, result?, msg.id, error?)
            this._writeLine(resp.ToJson())
        } else if (msg.type == "resp") {
            if msg.HasOwnProp("id") && this.pendingRequests.Has(msg.id) {
                promise := this.pendingRequests[msg.id]
                promise.done := true
                if msg.HasOwnProp("error") {
                    promise.error := msg.error
                } else {
                    promise.result := msg.data
                }
            }
        }
    }

    /**
     * 尝试重新连接管道（读取错误时自动调用）
     */
    _reconnect() {
        if this.hPipe {
            DllCall("CloseHandle", "Ptr", this.hPipe)
            this.hPipe := 0
        }
        Sleep(1000)
        try this._connect()
    }

    /**
     * 析构函数：停止定时器并关闭管道句柄
     */
    __Delete() {
        if this.readTimer
            SetTimer(this.readTimer, 0)
        if this.hPipe
            DllCall("CloseHandle", "Ptr", this.hPipe)
    }
}

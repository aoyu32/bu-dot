#Requires AutoHotkey v2.0
#Include ../../lib/JSON.ahk

; Message.ahk - 消息封装类，支持 req / resp / event 三种类型
class Message {
    type := ""       ; "req" | "resp" | "event"
    id := unset      ; 请求/响应的唯一 ID（可选）
    channel := unset ; 通道名称（可选）
    data := unset    ; 携带数据（可选）
    error := unset   ; 错误信息 { code, message, data? }（可选）

    /**
     * 构造函数
     * @param type    消息类型
     * @param channel 通道名（可选）
     * @param data    数据（可选）
     * @param id      请求 ID（可选，req 自动生成）
     */
    __New(type, channel?, data?, id?, error?) {
        this.type := type
        if IsSet(channel)
            this.channel := channel
        if IsSet(data)
            this.data := data
        if IsSet(id)
            this.id := id
        if IsSet(error)
            this.error := error
        if (type = "req" && !IsSet(id))
            this.id := this._GenerateId()
    }

    ; 生成格式统一的 ID：YYYYMMDDHHmmss_RAND
    _GenerateId() {
        return FormatTime(, "yyyyMMddHHmmss") "_" Random(1000, 9999)
    }

    ; 从 JSON 对象（Map）构建 Message 实例
    static FromJson(jsonObj) {
        type := jsonObj.Has("type") ? jsonObj["type"] : ""
        channel := jsonObj.Has("channel") ? jsonObj["channel"] : unset
        id := jsonObj.Has("id") ? jsonObj["id"] : unset
        data := jsonObj.Has("data") ? jsonObj["data"] : unset
        error := jsonObj.Has("error") ? jsonObj["error"] : unset
        return Message(type, channel?, data?, id?, error?)
    }

    ; 转换为 AHK Map，用于 JSON 序列化
    ; 注意：属性用 := unset 初始化后，若从未被赋值，
    ; 该属性会处于“未设置”状态，因此用 HasOwnProp() 判断，
    ; 而不能用 is unset（is 的右侧必须是类型，unset 不是类型，会导致语法错误）
    ToMap() {
        m := Map()
        m["type"] := this.type
        if this.HasOwnProp("id")
            m["id"] := this.id
        if this.HasOwnProp("channel")
            m["channel"] := this.channel
        if this.HasOwnProp("data")
            m["data"] := this.data
        if this.HasOwnProp("error")
            m["error"] := this.error
        return m
    }

    ; 序列化为 JSON 字符串
    ToJson() {
        return JSON.Dump(this.ToMap())
    }
}

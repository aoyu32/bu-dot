#Requires AutoHotkey v2.0
#Include pipe/index.ahk
#Include log\index.ahk
#Include error/index.ahk
Persistent

Logger.tag := 'pipe'
GlobalErrorHandler.Register()

client := PipeClient("ahk-pipe")

client.handle('connect', handleSake)

handleSake(msg) {
    Logger.recv('req', msg.channel, msg.data, msg.id)
    return '握手成功！'
}

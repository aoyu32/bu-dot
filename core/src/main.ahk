#Requires AutoHotkey v2.0
#Include pipe/index.ahk
Persistent

client := PipeClient("ahk-pipe")

client.handle('connect', handleSake)

handleSake(data) {
    OutputDebug("connect ==> " . data)
    return '[AHK] 握手成功！'
}

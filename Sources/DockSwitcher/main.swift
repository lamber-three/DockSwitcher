import Cocoa

// 创建应用实例并启动
let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate

// LSUIElement=true 在 Info.plist 中设置，不显示 Dock 图标
app.setActivationPolicy(.accessory)
app.run()

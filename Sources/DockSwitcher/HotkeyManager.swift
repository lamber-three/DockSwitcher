import Cocoa

class HotkeyManager {
    fileprivate var eventTap: CFMachPort?
    private var runLoopSource: CFRunLoopSource?
    var onHotkeyPressed: ((Int) -> Void)?

    /// 是否正在监听
    var isRunning: Bool { eventTap != nil }

    // 记录 keyDown 被拦截的 keyCode，用于同步拦截对应的 keyUp
    // ⚠️ 仅在主 RunLoop 的 CGEvent tap 回调中访问，不可从其他线程/队列操作
    fileprivate var suppressedKeyCodes: Set<Int64> = []

    /// 启动全局快捷键监听
    func start() -> Bool {
        // 先检查辅助功能权限（不弹系统提示，由 AppDelegate 统一处理 UI）
        if !AXIsProcessTrusted() {
            print("⚠️  尚未获得辅助功能权限")
            return false
        }

        // 同时监听 keyDown 和 keyUp，以便完整拦截 Option+数字 事件
        let eventMask: CGEventMask = (1 << CGEventType.keyDown.rawValue)
            | (1 << CGEventType.keyUp.rawValue)

        guard let tap = CGEvent.tapCreate(
            tap: .cgSessionEventTap,
            place: .headInsertEventTap,
            options: .defaultTap,
            eventsOfInterest: eventMask,
            callback: hotkeyCallback,
            userInfo: Unmanaged.passRetained(self).toOpaque()
        ) else {
            print("⚠️  无法创建 Event Tap（权限已授予但创建失败，请尝试重启应用）")
            return false
        }

        eventTap = tap
        runLoopSource = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, tap, 0)
        CFRunLoopAddSource(CFRunLoopGetCurrent(), runLoopSource, .commonModes)
        CGEvent.tapEnable(tap: tap, enable: true)

        print("✅  全局快捷键监听已启动 (Option + 1~9)")
        return true
    }

    /// 停止监听
    func stop() {
        if let tap = eventTap {
            CGEvent.tapEnable(tap: tap, enable: false)
            // 平衡 passRetained 的引用计数
            Unmanaged.passUnretained(self).release()
        }
        if let source = runLoopSource {
            CFRunLoopRemoveSource(CFRunLoopGetCurrent(), source, .commonModes)
        }
        eventTap = nil
        runLoopSource = nil
    }
}

// macOS 数字键 keyCode 映射
private let keyCodeToNumber: [Int64: Int] = [
    18: 1, 19: 2, 20: 3, 21: 4, 23: 5,
    22: 6, 26: 7, 28: 8, 25: 9, 29: 0
]

/// CGEvent tap 回调（C 函数指针）
private func hotkeyCallback(
    proxy: CGEventTapProxy,
    type: CGEventType,
    event: CGEvent,
    userInfo: UnsafeMutableRawPointer?
) -> Unmanaged<CGEvent>? {
    // 如果 tap 被系统禁用（超时或用户输入策略），重新启用
    if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
        if let userInfo = userInfo {
            let manager = Unmanaged<HotkeyManager>.fromOpaque(userInfo).takeUnretainedValue()
            if let tap = manager.eventTap {
                CGEvent.tapEnable(tap: tap, enable: true)
                print("🔄  Event Tap 被系统禁用，已重新启用")
            }
        }
        return Unmanaged.passRetained(event)
    }

    guard let userInfo = userInfo else {
        return Unmanaged.passRetained(event)
    }
    let manager = Unmanaged<HotkeyManager>.fromOpaque(userInfo).takeUnretainedValue()

    let keyCode = event.getIntegerValueField(.keyboardEventKeycode)

    // 处理 keyUp：如果对应的 keyDown 被拦截过，同样拦截 keyUp
    // 这样可以防止输入框中产生特殊字符
    if type == .keyUp {
        if manager.suppressedKeyCodes.remove(keyCode) != nil {
            return nil
        }
        return Unmanaged.passRetained(event)
    }

    guard type == .keyDown else {
        return Unmanaged.passRetained(event)
    }

    let flags = event.flags

    // 检查是否只按了 Option 键（不含 Command/Control/Shift）
    let isOptionOnly = flags.contains(.maskAlternate)
        && !flags.contains(.maskCommand)
        && !flags.contains(.maskControl)
        && !flags.contains(.maskShift)

    guard isOptionOnly else {
        return Unmanaged.passRetained(event)
    }

    // 匹配数字键 1-9
    if let number = keyCodeToNumber[keyCode], number >= 1 && number <= 9 {
        // 记录被拦截的 keyCode，用于后续拦截 keyUp
        manager.suppressedKeyCodes.insert(keyCode)
        manager.onHotkeyPressed?(number)
        // 返回 nil 拦截此事件，不传递给应用
        return nil
    }

    return Unmanaged.passRetained(event)
}

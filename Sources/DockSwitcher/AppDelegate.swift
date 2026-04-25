import Cocoa
import ServiceManagement

class AppDelegate: NSObject, NSApplicationDelegate {
    private var statusItem: NSStatusItem!
    private var hotkeyManager = HotkeyManager()
    private var dockApps: [DockApp] = []

    func applicationDidFinishLaunching(_ notification: Notification) {
        // 读取 Dock 应用列表
        refreshDockApps()

        // 设置菜单栏图标
        setupStatusBar()

        // 设置快捷键回调
        hotkeyManager.onHotkeyPressed = { [weak self] number in
            self?.switchToApp(at: number)
        }

        // 启动全局快捷键监听
        if !hotkeyManager.start() {
            // 权限不足时弹窗提示
            DispatchQueue.main.async { [weak self] in
                let alert = NSAlert()
                alert.messageText = "需要辅助功能权限"
                alert.informativeText = "请在 系统设置 > 隐私与安全 > 辅助功能 中授权 DockSwitcher，然后重新启动应用。\n\n注意：重新编译后可能需要先移除旧条目再重新添加。"
                alert.alertStyle = .warning
                alert.addButton(withTitle: "打开系统设置")
                alert.addButton(withTitle: "稍后")
                if alert.runModal() == .alertFirstButtonReturn {
                    NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")!)
                }

                // 启动定时器，等待用户授权后自动重试
                self?.waitForAccessibilityPermission()
            }
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        hotkeyManager.stop()
    }

    // MARK: - Dock App Switching

    private func switchToApp(at index: Int) {
        let i = index - 1 // Option+1 对应第 0 个
        guard i >= 0 && i < dockApps.count else {
            print("Dock 位置 \(index) 没有应用 (共 \(dockApps.count) 个)")
            return
        }

        let app = dockApps[i]
        print("切换到: \(app.name) -> \(app.url.path)")

        NSWorkspace.shared.openApplication(
            at: app.url,
            configuration: NSWorkspace.OpenConfiguration()
        ) { runningApp, error in
            if let error = error {
                print("启动失败: \(error.localizedDescription)")
            }
        }
    }

    // MARK: - Status Bar

    private func setupStatusBar() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)

        if let button = statusItem.button {
            button.title = "⌥"
        }

        rebuildMenu()
    }

    private func rebuildMenu() {
        let menu = NSMenu()

        menu.addItem(NSMenuItem(title: "DockSwitcher - Option+数字 切换应用", action: nil, keyEquivalent: ""))
        menu.addItem(NSMenuItem.separator())

        // 显示 Dock 应用列表
        for (i, app) in dockApps.enumerated() {
            let title = "⌥\(i + 1)  \(app.name)"
            let item = NSMenuItem(title: title, action: nil, keyEquivalent: "")
            if i < 9 {
                menu.addItem(item)
            }
        }

        if dockApps.isEmpty {
            menu.addItem(NSMenuItem(title: "未检测到 Dock 应用", action: nil, keyEquivalent: ""))
        }

        menu.addItem(NSMenuItem.separator())

        let refreshItem = NSMenuItem(title: "刷新 Dock 列表", action: #selector(refreshAction), keyEquivalent: "r")
        refreshItem.target = self
        menu.addItem(refreshItem)

        let launchItem = NSMenuItem(title: "开机自启", action: #selector(toggleLaunchAtLogin(_:)), keyEquivalent: "")
        launchItem.target = self
        launchItem.state = isLaunchAtLoginEnabled() ? .on : .off
        menu.addItem(launchItem)

        menu.addItem(NSMenuItem.separator())

        let quitItem = NSMenuItem(title: "退出", action: #selector(quitAction), keyEquivalent: "q")
        quitItem.target = self
        menu.addItem(quitItem)

        statusItem.menu = menu
    }

    // MARK: - Actions

    @objc private func refreshAction() {
        refreshDockApps()
        rebuildMenu()
        print("Dock 应用列表已刷新，共 \(dockApps.count) 个应用")

        // 如果监听尚未启动，尝试重新启动
        if !hotkeyManager.isRunning && AXIsProcessTrusted() {
            if hotkeyManager.start() {
                print("✅  快捷键监听已重新启动")
            }
        }
    }

    @objc private func toggleLaunchAtLogin(_ sender: NSMenuItem) {
        let service = SMAppService.mainApp
        do {
            if isLaunchAtLoginEnabled() {
                try service.unregister()
                sender.state = .off
                print("已关闭开机自启")
            } else {
                try service.register()
                sender.state = .on
                print("已开启开机自启")
            }
        } catch {
            print("设置开机自启失败: \(error.localizedDescription)")
            let alert = NSAlert()
            alert.messageText = "设置开机自启失败"
            alert.informativeText = error.localizedDescription
            alert.alertStyle = .warning
            alert.runModal()
        }
    }

    private func isLaunchAtLoginEnabled() -> Bool {
        return SMAppService.mainApp.status == .enabled
    }

    @objc private func quitAction() {
        NSApp.terminate(nil)
    }

    /// 等待用户授权辅助功能权限后自动启动监听（最多等待 5 分钟）
    private func waitForAccessibilityPermission() {
        var retryCount = 0
        let maxRetries = 150 // 2s * 150 = 5 分钟
        Timer.scheduledTimer(withTimeInterval: 2.0, repeats: true) { [weak self] timer in
            retryCount += 1
            if AXIsProcessTrusted() {
                timer.invalidate()
                print("✅  检测到辅助功能权限已授予，正在启动监听...")
                if self?.hotkeyManager.start() == true {
                    print("✅  快捷键监听已自动启动")
                }
            } else if retryCount >= maxRetries {
                timer.invalidate()
                print("⚠️  等待辅助功能权限超时，请授权后手动点击菜单栏刷新")
            }
        }
    }

    private func refreshDockApps() {
        dockApps = DockReader.readDockApps()
        print("已加载 Dock 应用:")
        for (i, app) in dockApps.enumerated() {
            print("  ⌥\(i + 1) -> \(app.name)")
        }
    }
}

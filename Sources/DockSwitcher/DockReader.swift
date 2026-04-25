import Foundation

struct DockApp {
    let name: String
    let url: URL
}

class DockReader {
    /// 读取 Dock 栏 persistent-apps 列表
    static func readDockApps() -> [DockApp] {
        let plistPath = NSHomeDirectory() + "/Library/Preferences/com.apple.dock.plist"
        guard let plistData = FileManager.default.contents(atPath: plistPath),
              let plist = try? PropertyListSerialization.propertyList(from: plistData, format: nil) as? [String: Any],
              let persistentApps = plist["persistent-apps"] as? [[String: Any]] else {
            // fallback: 用 defaults 命令读取
            return readDockAppsViaDefaults()
        }
        return parseDockApps(persistentApps)
    }

    /// 通过 defaults 命令读取 Dock 配置（备选方案）
    private static func readDockAppsViaDefaults() -> [DockApp] {
        let process = Process()
        let pipe = Pipe()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/defaults")
        process.arguments = ["export", "com.apple.dock", "-"]
        process.standardOutput = pipe

        do {
            try process.run()
        } catch {
            print("Failed to read Dock plist: \(error)")
            return []
        }

        // 先读取数据再等待退出，避免 pipe buffer 满时死锁
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        guard let plist = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any],
              let persistentApps = plist["persistent-apps"] as? [[String: Any]] else {
            return []
        }
        return parseDockApps(persistentApps)
    }

    /// 解析 persistent-apps 数组
    private static func parseDockApps(_ apps: [[String: Any]]) -> [DockApp] {
        var result: [DockApp] = []
        for app in apps {
            guard let tileData = app["tile-data"] as? [String: Any],
                  let fileData = tileData["file-data"] as? [String: Any],
                  let urlString = fileData["_CFURLString"] as? String else {
                continue
            }
            let name = tileData["file-label"] as? String ?? "Unknown"
            // URL 可能是 file:// 格式或普通路径
            let url: URL
            if urlString.hasPrefix("file://") {
                if let parsed = URL(string: urlString) {
                    url = parsed
                } else {
                    // URL(string:) 对含空格等字符的 URL 返回 nil，需 strip scheme 后用 fileURLWithPath
                    let path = String(urlString.dropFirst("file://".count))
                    url = URL(fileURLWithPath: path)
                }
            } else {
                url = URL(fileURLWithPath: urlString)
            }
            result.append(DockApp(name: name, url: url))
        }
        return result
    }
}

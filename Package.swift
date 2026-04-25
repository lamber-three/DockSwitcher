// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "DockSwitcher",
    platforms: [.macOS(.v13)],
    targets: [
        .executableTarget(
            name: "DockSwitcher",
            path: "Sources/DockSwitcher",
            linkerSettings: [
                .unsafeFlags([
                    "-Xlinker", "-sectcreate",
                    "-Xlinker", "__TEXT",
                    "-Xlinker", "__info_plist",
                    "-Xlinker", "Info.plist"
                ])
            ]
        )
    ]
)

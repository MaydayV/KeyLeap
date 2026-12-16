// swift-tools-version: 6.0

import PackageDescription

/// 自调试工具（本地控制通道、演示数据、自截图、keyleap-cli）只编进调试构建：
/// `swift build` 默认的 debug 配置会带上，`Scripts/build-app.sh --debug-tools` 显式传入；
/// 正式发行用的 release 配置不定义它，相关代码不会进入正式包。
let debugToolsSettings: [SwiftSetting] = [
    .define("KEYLEAP_DEBUG_TOOLS", .when(configuration: .debug))
]

let package = Package(
    name: "KeyLeap",
    platforms: [
        .macOS(.v15)
    ],
    products: [
        // Product name is the on-disk executable (CFBundleExecutable).
        .executable(name: "KeyLeap", targets: ["KeyLeap"]),
        .executable(name: "keyleap-cli", targets: ["KeyLeapCLI"]),
        .executable(name: "KeyLeapCoreBehaviorTests", targets: ["KeyLeapCoreBehaviorTests"]),
        .library(name: "KeyLeapCore", targets: ["KeyLeapCore"])
    ],
    dependencies: [
        .package(url: "https://github.com/sparkle-project/Sparkle.git", exact: "2.9.6")
    ],
    targets: [
        .target(
            name: "KeyLeapCore",
            swiftSettings: debugToolsSettings
        ),
        .executableTarget(
            name: "KeyLeap",
            dependencies: [
                "KeyLeapCore",
                .product(name: "Sparkle", package: "Sparkle")
            ],
            swiftSettings: debugToolsSettings,
            linkerSettings: [
                .unsafeFlags([
                    "-Xlinker", "-rpath",
                    "-Xlinker", "@loader_path/../Frameworks"
                ])
            ]
        ),
        .executableTarget(
            name: "KeyLeapCoreBehaviorTests",
            dependencies: ["KeyLeapCore"],
            swiftSettings: debugToolsSettings
        ),
        .executableTarget(
            name: "KeyLeapCLI",
            dependencies: ["KeyLeapCore"],
            swiftSettings: debugToolsSettings
        )
    ]
)

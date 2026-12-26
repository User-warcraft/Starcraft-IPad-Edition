// swift-tools-version:5.9
// SharedCore — 项目唯一正式游戏核心。
// 约束：平台无关，不依赖 UIKit / SwiftUI / SpriteKit / Metal 等任何 Apple 框架。
// Foundation 为 Swift 跨平台基础库（Windows/macOS/iPadOS 均可用），用于 JSON 数据加载，
// 不属于 Apple 专有 UI/渲染框架。
import PackageDescription

let package = Package(
    name: "SharedCore",
    products: [
        .library(name: "SharedCore", targets: ["SharedCore"])
    ],
    targets: [
        .target(name: "SharedCore"),
        .testTarget(name: "SharedCoreTests", dependencies: ["SharedCore"])
    ]
)

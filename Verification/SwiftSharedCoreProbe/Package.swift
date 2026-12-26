// swift-tools-version:5.9
// 验证探针：仅验证纯逻辑 Swift SharedCore 能否在 Windows 编译与测试。
// 不含任何 Apple 框架依赖（UIKit/SpriteKit/SwiftUI），因此可在 Windows 工具链编译。
import PackageDescription

let package = Package(
    name: "SharedCoreProbe",
    products: [
        .library(name: "SharedCoreProbe", targets: ["SharedCoreProbe"])
    ],
    targets: [
        .target(name: "SharedCoreProbe"),
        .testTarget(name: "SharedCoreProbeTests", dependencies: ["SharedCoreProbe"])
    ]
)

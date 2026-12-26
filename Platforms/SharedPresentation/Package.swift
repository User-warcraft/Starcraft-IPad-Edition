// swift-tools-version:5.9
// SharedPresentation — 平台无关的表现层（Phase 7）。
// 仅依赖 Foundation 与 SharedCore；Windows 可编译并 XCTest 实测，
// iPadOS 由 SwiftUI / SpriteKit 直接消费本层产出的视图模型与渲染快照。
// 约束：不 import UIKit / SwiftUI / SpriteKit / AVFoundation 等 Apple 专有框架。
import PackageDescription

let package = Package(
    name: "SharedPresentation",
    products: [
        .library(name: "SharedPresentation", targets: ["SharedPresentation"])
    ],
    dependencies: [
        .package(path: "../../SharedCore")
    ],
    targets: [
        .target(
            name: "SharedPresentation",
            dependencies: ["SharedCore"]
        ),
        .testTarget(
            name: "SharedPresentationTests",
            dependencies: ["SharedPresentation", "SharedCore"]
        )
    ]
)

// swift-tools-version:5.9
// FrameExporter — Windows 可见化验证工具。
// 直接驱动唯一正式核心（SharedCore + SharedPresentation）产出真实帧快照 JSON，
// 供 PHASE7_VISUAL_PREVIEW.html 回放；不含第二套模拟逻辑。
import PackageDescription

let package = Package(
    name: "FrameExporter",
    products: [
        .executable(name: "FrameExporter", targets: ["FrameExporter"])
    ],
    dependencies: [
        .package(path: "../../SharedCore"),
        .package(path: "../../Platforms/SharedPresentation")
    ],
    targets: [
        .executableTarget(
            name: "FrameExporter",
            dependencies: ["SharedCore", "SharedPresentation"])
    ]
)

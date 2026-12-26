import Foundation

/// 统一通过 `#filePath` 动态定位项目根目录与 Data/，
/// 禁止任何开发机绝对路径（Windows/macOS/Linux 共用同一套测试源码）。
enum TestPaths {
    /// 本文件位于 `SharedCore/Tests/SharedCoreTests/`，逐级上溯四级即项目根。
    static let projectRoot: URL = {
        let file = URL(fileURLWithPath: #filePath)
        return file.deletingLastPathComponent()   // SharedCoreTests
            .deletingLastPathComponent()          // Tests
            .deletingLastPathComponent()          // SharedCore
            .deletingLastPathComponent()          // project root
    }()

    static let dataRoot: URL = {
        projectRoot.appendingPathComponent("Data", isDirectory: true)
    }()

    static var contentDirectory: URL {
        dataRoot.appendingPathComponent("content", isDirectory: true)
    }

    /// `Data/maps/<name>` 地图文件 URL。
    static func map(_ name: String) -> URL {
        dataRoot.appendingPathComponent("maps/\(name)")
    }

    /// `Data/content/<name>` 内容定义文件 URL。
    static func content(_ name: String) -> URL {
        contentDirectory.appendingPathComponent(name)
    }
}

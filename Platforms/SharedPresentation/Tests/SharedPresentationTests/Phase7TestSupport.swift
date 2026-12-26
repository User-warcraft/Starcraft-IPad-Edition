import Foundation
import SharedCore
@testable import SharedPresentation

enum Phase7TestSupport {
    static var dataRoot: URL {
        var dir = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
        for _ in 0..<8 {
            if FileManager.default.fileExists(
                atPath: dir.appendingPathComponent("Data/content/terran.json").path) {
                return dir.appendingPathComponent("Data")
            }
            dir = dir.deletingLastPathComponent()
        }
        fatalError("Cannot locate project Data directory from \(#filePath)")
    }

    static var catalog: ContentCatalog {
        // swiftlint:disable:next force_try
        try! ContentLoader.loadAll(from: dataRoot.appendingPathComponent("content"))
    }

    static func makeSession() -> GameSessionController {
        GameSessionController(dataRoot: dataRoot,
                              viewportWidth: 640, viewportHeight: 480)
    }

    static func jsonString<T: Encodable>(_ value: T) -> String {
        let enc = JSONEncoder()
        enc.outputFormatting = [.sortedKeys]
        // swiftlint:disable:next force_try
        let data = try! enc.encode(value)
        return String(data: data, encoding: .utf8) ?? ""
    }
}

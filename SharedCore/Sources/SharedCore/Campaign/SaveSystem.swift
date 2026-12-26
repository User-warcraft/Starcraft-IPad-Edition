import Foundation

/// 确定性存档文件。包含完整 GameState 与战役进度索引。
public struct SaveFile: Codable, Equatable, Sendable {
    public let formatVersion: Int
    public let campaignID: String?
    public let levelIndex: Int
    public let state: GameState

    public init(formatVersion: Int = SaveSystem.currentFormatVersion,
                campaignID: String? = nil,
                levelIndex: Int = 0,
                state: GameState) {
        self.formatVersion = formatVersion
        self.campaignID = campaignID
        self.levelIndex = levelIndex
        self.state = state
    }
}

public enum SaveError: Error, Equatable, CustomStringConvertible {
    case unsupportedVersion(Int)
    case invalidSnapshot(String)
    case writeFailed(String)
    case readFailed(String)
    case decodeFailed(String)

    public var description: String {
        switch self {
        case .unsupportedVersion(let v): return "不支持的存档版本: \(v)"
        case .invalidSnapshot(let d): return "存档快照非法: \(d)"
        case .writeFailed(let path): return "存档写入失败: \(path)"
        case .readFailed(let path): return "存档读取失败: \(path)"
        case .decodeFailed(let d): return "存档解码失败: \(d)"
        }
    }
}

/// 存档系统（Phase 6）：JSON 确定性编码 + 版本校验 + 磁盘读写。
public enum SaveSystem {
    public static let currentFormatVersion = 1

    private static var encoder: JSONEncoder {
        let e = JSONEncoder()
        e.outputFormatting = [.sortedKeys]
        return e
    }

    public static func encode(_ file: SaveFile) throws -> Data {
        try validate(file)
        return try encoder.encode(file)
    }

    public static func decode(_ data: Data) throws -> SaveFile {
        // 先探测版本，避免未来版本结构变化时被底层解码错误掩盖。
        struct VersionProbe: Decodable { let formatVersion: Int }
        if let probe = try? JSONDecoder().decode(VersionProbe.self, from: data),
           probe.formatVersion != currentFormatVersion {
            throw SaveError.unsupportedVersion(probe.formatVersion)
        }
        let file: SaveFile
        do { file = try JSONDecoder().decode(SaveFile.self, from: data) }
        catch { throw SaveError.decodeFailed("\(error)") }
        try validate(file)
        return file
    }

    public static func save(_ file: SaveFile, to url: URL) throws {
        let data = try encode(file)
        do {
            try data.write(to: url, options: .atomic)
        } catch {
            throw SaveError.writeFailed(url.path)
        }
    }

    public static func load(from url: URL) throws -> SaveFile {
        guard FileManager.default.fileExists(atPath: url.path) else {
            throw SaveError.readFailed(url.path)
        }
        let data: Data
        do { data = try Data(contentsOf: url) }
        catch { throw SaveError.readFailed(url.path) }
        return try decode(data)
    }

    private static func validate(_ file: SaveFile) throws {
        guard file.formatVersion == currentFormatVersion else {
            throw SaveError.unsupportedVersion(file.formatVersion)
        }
        guard file.levelIndex >= 0 else {
            throw SaveError.invalidSnapshot("levelIndex 为负")
        }
        guard !file.state.players.isEmpty else {
            throw SaveError.invalidSnapshot("players 为空")
        }
        if file.campaignID != nil && file.state.scenarioState == nil {
            throw SaveError.invalidSnapshot("战役存档缺少 scenarioState")
        }
        if let scenario = file.state.scenarioState, scenario.scenarioID.isEmpty {
            throw SaveError.invalidSnapshot("scenarioID 为空")
        }
    }
}

import Foundation

/// 数据系统错误。集中定义，便于上层报告与测试。
public enum DataError: Error, Equatable, CustomStringConvertible {
    case fileNotFound(String)
    case readFailed(String)
    case decodeFailed(String)
    case validationFailed(String)

    public var description: String {
        switch self {
        case .fileNotFound(let path): return "数据文件不存在: \(path)"
        case .readFailed(let path):   return "数据文件读取失败: \(path)"
        case .decodeFailed(let detail): return "JSON 解码失败: \(detail)"
        case .validationFailed(let detail): return "数据校验失败: \(detail)"
        }
    }
}

/// 玩家数据的可解码传输对象（DTO）。与领域模型 Player 分离，便于独立校验。
struct PlayerDTO: Codable {
    let id: Int
    let name: String
    let isNeutral: Bool?
}

/// 玩家集合的 JSON 根结构。
struct PlayersFileDTO: Codable {
    let players: [PlayerDTO]
}

/// JSON 数据加载器。
/// 职责：从磁盘读取 JSON（Foundation 跨平台基础库，非 Apple UI 框架），
/// 解码为 DTO，做结构校验，返回领域对象或明确的错误。
public enum DataLoader {
    /// 从指定 URL 加载 GameConfiguration。
    public static func loadConfiguration(from url: URL) throws -> GameConfiguration {
        let data = try readData(at: url)
        let decoder = JSONDecoder()
        let config: GameConfiguration
        do {
            config = try decoder.decode(GameConfiguration.self, from: data)
        } catch {
            throw DataError.decodeFailed("\(url.lastPathComponent): \(error)")
        }
        do {
            try config.validate()
        } catch let e as ConfigurationError {
            throw DataError.validationFailed(e.description)
        }
        return config
    }

    /// 从指定 URL 加载玩家列表。
    public static func loadPlayers(from url: URL) throws -> [Player] {
        let data = try readData(at: url)
        let decoder = JSONDecoder()
        let file: PlayersFileDTO
        do {
            file = try decoder.decode(PlayersFileDTO.self, from: data)
        } catch {
            throw DataError.decodeFailed("\(url.lastPathComponent): \(error)")
        }
        guard !file.players.isEmpty else {
            throw DataError.validationFailed("玩家列表不能为空")
        }
        var seen = Set<Int>()
        var result: [Player] = []
        for p in file.players {
            guard p.id >= 0 else {
                throw DataError.validationFailed("玩家 id 不能为负: \(p.id)")
            }
            guard seen.insert(p.id).inserted else {
                throw DataError.validationFailed("玩家 id 重复: \(p.id)")
            }
            result.append(Player(id: p.id, name: p.name, isNeutral: p.isNeutral ?? false))
        }
        return result
    }

    /// 读取文件数据的内部方法，统一产生 fileNotFound / readFailed 错误。
    private static func readData(at url: URL) throws -> Data {
        guard FileManager.default.fileExists(atPath: url.path) else {
            throw DataError.fileNotFound(url.path)
        }
        do {
            return try Data(contentsOf: url)
        } catch {
            throw DataError.readFailed(url.path)
        }
    }
}

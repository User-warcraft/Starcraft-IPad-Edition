import Foundation

/// 模拟的全局不可变配置。数值来自外部 JSON 数据，不硬编码在游戏逻辑中。
/// Phase 1 仅包含固定步长模拟所需的最小字段。
public struct GameConfiguration: Codable, Equatable, Sendable {
    /// 每秒逻辑 tick 数。固定步长的基准。
    public let tickHz: Int
    /// 地图网格宽度（格）。
    public let mapWidth: Int
    /// 地图网格高度（格）。
    public let mapHeight: Int

    public init(tickHz: Int, mapWidth: Int, mapHeight: Int) {
        self.tickHz = tickHz
        self.mapWidth = mapWidth
        self.mapHeight = mapHeight
    }

    /// 单个 tick 的时长（秒）。固定步长 = 1 / tickHz。
    public var tickDuration: Double {
        return 1.0 / Double(tickHz)
    }

    /// 基础校验：拒绝会导致模拟异常的配置。
    public func validate() throws {
        guard tickHz > 0 else { throw ConfigurationError.invalidTickHz(tickHz) }
        guard mapWidth > 0 else { throw ConfigurationError.invalidMapSize(mapWidth, mapHeight) }
        guard mapHeight > 0 else { throw ConfigurationError.invalidMapSize(mapWidth, mapHeight) }
    }
}

public enum ConfigurationError: Error, Equatable, CustomStringConvertible {
    case invalidTickHz(Int)
    case invalidMapSize(Int, Int)

    public var description: String {
        switch self {
        case .invalidTickHz(let hz):
            return "tickHz 必须大于 0，实际为 \(hz)"
        case .invalidMapSize(let w, let h):
            return "地图尺寸必须为正，实际为 \(w)x\(h)"
        }
    }
}

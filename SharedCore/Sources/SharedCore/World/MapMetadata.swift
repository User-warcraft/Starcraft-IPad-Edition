import Foundation

// MARK: - Phase 6 自定义地图元数据
// 地图除地形与规则外，还描述玩家出生点、初始矿点与可读说明。
// 全部为值类型，确定性排序，便于战役加载与测试。

/// 玩家出生点。
public struct PlayerSpawn: Codable, Equatable, Sendable {
    public let playerID: PlayerID
    public let position: GridPosition
    public let race: Race?

    public init(playerID: PlayerID, position: GridPosition, race: Race? = nil) {
        self.playerID = playerID
        self.position = position
        self.race = race
    }
}

/// 地图上的资源锚点（矿脉/气矿）。
public struct MapResourceAnchor: Codable, Equatable, Sendable {
    public let kind: ResourceKind
    public let position: GridPosition
    public let remaining: Int

    public init(kind: ResourceKind, position: GridPosition, remaining: Int) {
        self.kind = kind
        self.position = position
        self.remaining = max(0, remaining)
    }
}

/// 地图元信息（可选；旧地图 JSON 无需提供）。
public struct MapMetadata: Codable, Equatable, Sendable {
    public let description: String
    /// 出生点按 playerID 升序保存。
    public let spawns: [PlayerSpawn]
    /// 资源锚点按 (kind, x, y) 升序保存。
    public let resources: [MapResourceAnchor]

    public static let empty = MapMetadata(description: "", spawns: [], resources: [])

    public init(description: String = "",
                spawns: [PlayerSpawn] = [],
                resources: [MapResourceAnchor] = []) {
        self.description = description
        self.spawns = spawns.sorted { $0.playerID < $1.playerID }
        self.resources = resources.sorted { a, b in
            if a.kind != b.kind { return a.kind.rawValue < b.kind.rawValue }
            if a.position.x != b.position.x { return a.position.x < b.position.x }
            return a.position.y < b.position.y
        }
    }

    public func spawn(for playerID: PlayerID) -> PlayerSpawn? {
        return spawns.first { $0.playerID == playerID }
    }
}

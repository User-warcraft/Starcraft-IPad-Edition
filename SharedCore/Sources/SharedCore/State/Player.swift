import Foundation

/// 阵营/玩家标识。使用 Int 便于确定性序列化与跨平台一致。
public typealias PlayerID = Int

/// 玩家（或中立阵营）的基础数据。
/// Phase 1 只保留身份信息，不实现资源/科技/人口（属 Phase 2+）。
public struct Player: Codable, Equatable, Sendable {
    public let id: PlayerID
    public let name: String
    /// 是否中立（如地图上的中立建筑/资源点归属）。
    public let isNeutral: Bool

    public init(id: PlayerID, name: String, isNeutral: Bool = false) {
        self.id = id
        self.name = name
        self.isNeutral = isNeutral
    }
}

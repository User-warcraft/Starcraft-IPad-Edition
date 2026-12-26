import Foundation

/// 实体标识。使用 UInt64 单调递增，由 GameState 统一分配，保证确定性。
public typealias EntityID = UInt64

/// 实体在网格中的坐标（Phase 1 仅整数格坐标，不含亚格位移）。
public struct GridPosition: Codable, Equatable, Hashable, Sendable {
    public let x: Int
    public let y: Int

    public init(x: Int, y: Int) {
        self.x = x
        self.y = y
    }
}

/// 实体的最小数据结构。
/// 注意：这里不硬编码任何具体单位属性（HP/伤害/射程等）——那是 Phase 2+ 的数据驱动内容，
/// 届时实体通过 typeKey 引用 Data/ 中的单位定义。Phase 1 只验证"实体可被创建与存储"。
public struct Entity: Codable, Equatable, Sendable {
    public let id: EntityID
    /// 引用数据表的外键（Phase 1 可为占位字符串，不作为完整单位）。
    public let typeKey: String
    public let ownerID: PlayerID
    public let position: GridPosition

    public init(id: EntityID, typeKey: String, ownerID: PlayerID, position: GridPosition) {
        self.id = id
        self.typeKey = typeKey
        self.ownerID = ownerID
        self.position = position
    }
}

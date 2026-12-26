import Foundation

/// Phase 8（R-20）：占用格空间哈希索引。
/// 以「格坐标 → 占位实体 ID 列表」建索引，把重复碰撞查询从
/// O(查询数 × 占位数 × 建筑格数) 降为 O(查询数 × 待放置格数 + 索引构建)。
/// 只读值类型，按实体 ID 升序构建，保证确定性。
public struct OccupancyIndex: Sendable {
    /// 全部被占用格（供寻路快速排除，按插入顺序无关的集合使用）。
    public let blockedCells: Set<GridPosition>
    private let cellToEntities: [GridPosition: [EntityID]]
    private let placements: [EntityID: EntityPlacement]

    public init(_ placements: [EntityPlacement]) {
        let sorted = placements.sorted { $0.entityID < $1.entityID }
        var map: [GridPosition: [EntityID]] = [:]
        var byID: [EntityID: EntityPlacement] = [:]
        var blocked = Set<GridPosition>()
        for p in sorted {
            byID[p.entityID] = p
            for cell in p.occupiedCells {
                blocked.insert(cell)
                map[cell, default: []].append(p.entityID)
            }
        }
        self.cellToEntities = map
        self.placements = byID
        self.blockedCells = blocked
    }

    /// 与给定占位重叠的候选实体 ID（升序、去重、忽略自身）。
    public func candidateIDs(for placement: EntityPlacement) -> [EntityID] {
        var ids = Set<EntityID>()
        for cell in placement.occupiedCells {
            if let list = cellToEntities[cell] { ids.formUnion(list) }
        }
        return ids.sorted()
    }

    /// 等价 `SpatialSystem.collides(_:with:in:)` 的索引加速版本。
    public func collides(_ placement: EntityPlacement, in map: GridMap) -> Bool {
        guard SpatialSystem.fitsInBounds(placement, in: map),
              SpatialSystem.terrainPassable(placement, in: map) else { return true }
        for id in candidateIDs(for: placement) where id != placement.entityID {
            if placements[id] != nil { return true }
        }
        return false
    }

    public func canPlace(_ placement: EntityPlacement, in map: GridMap) -> Bool {
        !collides(placement, in: map)
    }

    public var placementCount: Int { placements.count }
}

extension SpatialSystem {
    /// 使用空间哈希索引的碰撞检查（与线性版本结果完全一致）。
    public static func collides(
        _ placement: EntityPlacement,
        index: OccupancyIndex,
        in map: GridMap
    ) -> Bool {
        return index.collides(placement, in: map)
    }

    public static func canPlace(
        _ placement: EntityPlacement,
        index: OccupancyIndex,
        in map: GridMap
    ) -> Bool {
        return index.canPlace(placement, in: map)
    }
}

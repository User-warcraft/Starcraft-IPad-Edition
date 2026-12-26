import Foundation

/// 实体占地尺寸（格）。单位与建筑可配置不同值（如单位 1x1、建筑 3x3）。
/// 数据来自外部配置，不硬编码在模拟器里。
public struct Footprint: Codable, Equatable, Sendable {
    public let width: Int
    public let height: Int

    public init(width: Int, height: Int) {
        self.width = width
        self.height = height
    }

    /// 单位常用默认占地。
    public static let unit = Footprint(width: 1, height: 1)

    public var cellCount: Int {
        return width * height
    }

    public func validate() throws {
        guard width > 0, height > 0 else {
            throw MapError.invalidSize(width, height)
        }
    }
}

/// 一个实体在地图上的空间占位声明。
/// 与 Entity 分离：Entity 只存类型与逻辑位置，占格规则由 footprint 配置决定。
public struct EntityPlacement: Codable, Equatable, Sendable {
    public let entityID: EntityID
    /// 占位矩形左上角（最小 x/y）格坐标。
    public let origin: GridPosition
    public let footprint: Footprint

    public init(entityID: EntityID, origin: GridPosition, footprint: Footprint) {
        self.entityID = entityID
        self.origin = origin
        self.footprint = footprint
    }

    /// 该占位覆盖的所有格坐标（行优先顺序，确定性）。
    public var occupiedCells: [GridPosition] {
        var result: [GridPosition] = []
        result.reserveCapacity(footprint.cellCount)
        for dy in 0..<footprint.height {
            for dx in 0..<footprint.width {
                result.append(GridPosition(x: origin.x + dx, y: origin.y + dy))
            }
        }
        return result
    }
}

/// 空间占格系统：边界检查 + 碰撞检查。
/// 纯函数式，无状态，确定性；不修改任何实体，只做查询判断。
public enum SpatialSystem {
    /// 占位是否完全落在地图界内。
    public static func fitsInBounds(_ placement: EntityPlacement, in map: GridMap) -> Bool {
        return placement.occupiedCells.allSatisfy { map.isInBounds($0) }
    }

    /// 占位覆盖的每一格是否都通行（不可通行地形上不能放置）。
    public static func terrainPassable(_ placement: EntityPlacement, in map: GridMap) -> Bool {
        return placement.occupiedCells.allSatisfy { map.isPassable($0) }
    }

    /// 占位是否与已存在的其他占位冲突（重叠）。自身 ID 被忽略。
    public static func collides(
        _ placement: EntityPlacement,
        with others: [EntityPlacement],
        in map: GridMap
    ) -> Bool {
        // 先做边界与地形检查：越界或落在障碍上视为不可放置。
        guard fitsInBounds(placement, in: map), terrainPassable(placement, in: map) else {
            return true
        }
        let cells = Set(placement.occupiedCells)
        for other in others where other.entityID != placement.entityID {
            for occupied in other.occupiedCells where cells.contains(occupied) {
                return true
            }
        }
        return false
    }

    /// 综合放置校验：界内 + 地形通行 + 无碰撞。
    public static func canPlace(
        _ placement: EntityPlacement,
        among others: [EntityPlacement],
        in map: GridMap
    ) -> Bool {
        return !collides(placement, with: others, in: map)
    }
}

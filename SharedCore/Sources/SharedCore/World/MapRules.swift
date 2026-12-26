import Foundation

/// 地图特殊规则（Phase 4）。全部字段可选、带默认值，旧地图 JSON 无需修改即可加载。
/// 所有坐标数组按 (x, y) 升序保存，保证 GameState 字节级确定性。
public struct MapRules: Codable, Equatable, Sendable {
    /// 高地单位视野加成（Brood War 近似 +1）。
    public var highGroundSightBonus: Int
    /// 高地远程单位对低地目标的射程加成（近似 +1）。
    public var highGroundRangeBonus: Int
    /// 近战单位（射程 1）是否不能跨越高度差攻击。
    public var meleeElevationBlock: Bool
    /// 地面单位是否不能直接跨越悬崖（高度差 != 0），必须走坡道。
    public var cliffBlocksGroundMovement: Bool
    /// 可跨越高度差的坡道格（同时具有相邻高/低地）。
    public var ramps: [GridPosition]
    /// 菌毯覆盖格（Zerg 地面单位速度加成）。
    public var creepCells: [GridPosition]
    /// 菌毯上的 Zerg 地面单位速度倍率。
    public var creepSpeedMultiplier: Double
    /// 溅射是否伤害友方单位（Brood War 为 true；默认关闭以保持 Phase 3 兼容）。
    public var splashFriendlyFire: Bool
    /// 高地对低地伤害倍率加成（0.0 = 忠实原版无加成；可由自定义地图开启）。
    public var highGroundDamageBonus: Double
    /// 探测单位探测半径额外加成。
    public var detectionRangeBonus: Int

    public static let `default` = MapRules()

    public init(
        highGroundSightBonus: Int = 1,
        highGroundRangeBonus: Int = 1,
        meleeElevationBlock: Bool = true,
        cliffBlocksGroundMovement: Bool = true,
        ramps: [GridPosition] = [],
        creepCells: [GridPosition] = [],
        creepSpeedMultiplier: Double = 1.25,
        splashFriendlyFire: Bool = false,
        highGroundDamageBonus: Double = 0.0,
        detectionRangeBonus: Int = 0
    ) {
        self.highGroundSightBonus = max(0, highGroundSightBonus)
        self.highGroundRangeBonus = max(0, highGroundRangeBonus)
        self.meleeElevationBlock = meleeElevationBlock
        self.cliffBlocksGroundMovement = cliffBlocksGroundMovement
        self.ramps = MapRules.sortedUnique(ramps)
        self.creepCells = MapRules.sortedUnique(creepCells)
        self.creepSpeedMultiplier = creepSpeedMultiplier.isFinite && creepSpeedMultiplier > 0
            ? creepSpeedMultiplier : 1.0
        self.splashFriendlyFire = splashFriendlyFire
        self.highGroundDamageBonus = highGroundDamageBonus.isFinite && highGroundDamageBonus >= 0
            ? highGroundDamageBonus : 0.0
        self.detectionRangeBonus = max(0, detectionRangeBonus)
    }

    private static func sortedUnique(_ positions: [GridPosition]) -> [GridPosition] {
        var seen = Set<GridPosition>()
        var result: [GridPosition] = []
        for p in positions where seen.insert(p).inserted {
            result.append(p)
        }
        return result.sorted {
            if $0.x != $1.x { return $0.x < $1.x }
            return $0.y < $1.y
        }
    }

    // MARK: - 规则查询

    public func elevation(at p: GridPosition, in map: GridMap) -> Int {
        return map.terrain(at: p)?.elevation ?? 0
    }

    public func isRamp(_ p: GridPosition) -> Bool {
        return ramps.contains(p)
    }

    public func isCreep(_ p: GridPosition) -> Bool {
        return creepCells.contains(p)
    }

    /// 地面单位能否从 from 跨入 to（悬崖与坡道规则）。
    public func canGroundStep(from: GridPosition, to: GridPosition, in map: GridMap) -> Bool {
        guard map.isPassable(to) else { return false }
        guard cliffBlocksGroundMovement, !isRamp(from), !isRamp(to) else { return true }
        return elevation(at: from, in: map) == elevation(at: to, in: map)
    }

    /// 地面移动速度倍率（菌毯只影响 Zerg 地面单位）。
    public func groundSpeedMultiplier(
        for def: UnitDefinition,
        at p: GridPosition
    ) -> Double {
        guard def.race == .zerg, !def.isBuilding, !def.isFlying, isCreep(p) else { return 1.0 }
        return creepSpeedMultiplier
    }

    /// 有效视野（高地加成）。
    public func effectiveSight(baseSight: Int, at p: GridPosition, in map: GridMap) -> Int {
        let terrainBonus = map.terrain(at: p) == .highGround ? highGroundSightBonus : 0
        return baseSight + terrainBonus
    }

    /// 有效探测半径（探测单位）。
    public func effectiveDetectionRadius(baseSight: Int, at p: GridPosition, in map: GridMap) -> Int {
        return effectiveSight(baseSight: baseSight, at: p, in: map) + detectionRangeBonus
    }
}

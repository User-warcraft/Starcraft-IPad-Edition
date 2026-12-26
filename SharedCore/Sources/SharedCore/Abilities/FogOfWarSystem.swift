import Foundation

/// 战争迷雾系统（Phase 6）。
/// 规则：
/// - 仅当 `state.fogEnabled == true` 时启用（Phase 1–5 默认关闭，保持既有行为与性能）。
/// - 每 tick 按玩家 ID 升序重算可见格：己方所有存活单位/建筑提供曼哈顿半径视野，
///   半径取 `MapRules.effectiveSight`（含高地视野加成）。
/// - 已探索格只增不减，按 (x, y) 升序存储，保证字节级确定性。
/// - 敌方单位可见性 = 位于可见格内 && 通过 `VisibilitySystem.isRevealed`（隐形/探测判定）。
public enum FogOfWarSystem {
    /// 重算全部玩家的可见格与已探索格。
    public static func advanceOneTick(in state: inout GameState, catalog: ContentCatalog) {
        guard state.fogEnabled, let map = state.map else { return }
        let rules = state.activeMapRules
        let playerIDs = state.players.map { $0.id }.sorted()
        let entities = state.entities
            .filter { state.vitals[$0.id]?.isAlive == true }
            .sorted { $0.id < $1.id }

        for playerID in playerIDs {
            var visible: [GridPosition] = []
            for entity in entities where entity.ownerID == playerID {
                guard let def = catalog.unit(entity.typeKey), def.sight > 0 else { continue }
                let radius = rules.effectiveSight(baseSight: def.sight,
                                                  at: entity.position, in: map)
                visible.append(contentsOf: cellsWithin(manhattanRadius: radius,
                                                       of: entity.position, in: map))
            }
            let sortedVisible = PlayerVisionState.sortedUnique(visible)
            var vision = state.visionStates[playerID] ?? PlayerVisionState(playerID: playerID)
            vision.visibleCells = sortedVisible
            vision.reveal(sortedVisible)
            state.visionStates[playerID] = vision
        }
    }

    /// 指定玩家当前能否看到某格（fog 关闭时永远可见）。
    public static func isPositionVisible(
        _ p: GridPosition,
        to playerID: PlayerID,
        in state: GameState
    ) -> Bool {
        guard state.fogEnabled else { return true }
        return state.visionStates[playerID]?.isVisible(p) ?? false
    }

    /// 指定玩家当前能否看到某格（含已探索但未处于视野内的灰区）。
    public static func isPositionExplored(
        _ p: GridPosition,
        to playerID: PlayerID,
        in state: GameState
    ) -> Bool {
        guard state.fogEnabled else { return true }
        return state.visionStates[playerID]?.isExplored(p) ?? false
    }

    /// 指定玩家能否看到某实体（同时受迷雾与隐形/探测规则约束）。
    public static func isEntityVisible(
        _ entityID: EntityID,
        to playerID: PlayerID,
        in state: GameState,
        catalog: ContentCatalog
    ) -> Bool {
        guard let entity = state.entity(withID: entityID),
              state.vitals[entityID]?.isAlive == true else { return false }
        guard VisibilitySystem.isRevealed(entityID, to: playerID,
                                          in: state, catalog: catalog) else { return false }
        return isPositionVisible(entity.position, to: playerID, in: state)
    }

    /// 触发器 revealRegion 动作：把区域内格永久加入已探索集合。
    public static func revealRegion(
        _ region: MapRegion,
        to playerID: PlayerID,
        in state: inout GameState
    ) {
        guard state.fogEnabled, let map = state.map else { return }
        let cells = region.cells.filter { map.isInBounds($0) }
        var vision = state.visionStates[playerID] ?? PlayerVisionState(playerID: playerID)
        vision.reveal(cells)
        state.visionStates[playerID] = vision
    }

    /// 曼哈顿距离球形视野（与 VisibilitySystem 探测器半径口径一致）。
    private static func cellsWithin(
        manhattanRadius radius: Int,
        of center: GridPosition,
        in map: GridMap
    ) -> [GridPosition] {
        var out: [GridPosition] = []
        for dy in -radius...radius {
            let span = radius - abs(dy)
            let y = center.y + dy
            guard y >= 0, y < map.height else { continue }
            for dx in -span...span {
                let x = center.x + dx
                guard x >= 0, x < map.width else { continue }
                out.append(GridPosition(x: x, y: y))
            }
        }
        return out
    }
}

import Foundation

/// 隐形、探测与 Burrow 可见性系统（Phase 4）。
/// 规则：
/// - 永久隐形单位（Dark Templar）、技能隐形单位、潜地单位（Burrow）默认对敌方不可见。
/// - 仅当敌方拥有存活探测单位（isDetector）在探测半径内时可见。
/// - 离开探测范围后可见性短暂保留 detectionHoldTicks，避免逐 tick 闪烁。
/// - 同阵营始终可见；非隐形/非潜地单位始终可见。
public enum VisibilitySystem {
    /// 离开探测范围后保持可见的 tick 数（约 0.5 秒）。
    public static let detectionHoldTicks = 15

    /// 是否处于隐形（含永久隐形）。
    public static func isCloaked(
        _ entityID: EntityID,
        in state: GameState,
        catalog: ContentCatalog
    ) -> Bool {
        guard let entity = state.entity(withID: entityID),
              let def = catalog.unit(entity.typeKey),
              let vitals = state.vitals[entityID],
              vitals.isAlive else { return false }
        return def.isPermanentCloak || vitals.cloaked
    }

    /// 是否潜地。
    public static func isBurrowed(_ entityID: EntityID, in state: GameState) -> Bool {
        return state.vitals[entityID]?.burrowed == true
    }

    /// 是否需要探测才能被敌方发现/锁定。
    public static func isHidden(
        _ entityID: EntityID,
        in state: GameState,
        catalog: ContentCatalog
    ) -> Bool {
        return isCloaked(entityID, in: state, catalog: catalog) ||
               isBurrowed(entityID, in: state)
    }

    /// 指定玩家能否发现/锁定目标（含隐形、潜地、探测与可见性残留）。
    public static func isRevealed(
        _ targetID: EntityID,
        to viewerOwnerID: PlayerID,
        in state: GameState,
        catalog: ContentCatalog
    ) -> Bool {
        guard let target = state.entity(withID: targetID),
              let vitals = state.vitals[targetID], vitals.isAlive else { return false }
        if target.ownerID == viewerOwnerID { return true }
        guard isHidden(targetID, in: state, catalog: catalog) else { return true }
        if vitals.detectedTicks > 0 { return true }
        return hasDetector(viewerOwnerID, seeing: target, in: state, catalog: catalog)
    }

    /// 攻击/技能目标可见性判定。
    public static func canTarget(
        observerOwnerID: PlayerID,
        targetID: EntityID,
        in state: GameState,
        catalog: ContentCatalog
    ) -> Bool {
        return isRevealed(targetID, to: observerOwnerID, in: state, catalog: catalog)
    }

    /// 指定探测方阵营是否有存活探测单位覆盖目标位置。
    public static func hasDetector(
        _ viewerOwnerID: PlayerID,
        seeing target: Entity,
        in state: GameState,
        catalog: ContentCatalog
    ) -> Bool {
        guard let map = state.map else { return false }
        let rules = state.activeMapRules
        let detectors = state.entities
            .filter { $0.ownerID == viewerOwnerID && catalog.unit($0.typeKey)?.isDetector == true }
            .sorted { $0.id < $1.id }
        for detector in detectors {
            guard let dDef = catalog.unit(detector.typeKey),
                  let dv = state.vitals[detector.id],
                  dv.isAlive, dv.stasisTicks == 0 else { continue }
            let radius = rules.effectiveDetectionRadius(baseSight: dDef.sight,
                                                        at: detector.position, in: map)
            if manhattan(detector.position, target.position) <= radius { return true }
        }
        return false
    }

    /// 是否有任意敌对探测单位覆盖该隐藏目标。
    public static func isDetectedByEnemy(
        _ targetID: EntityID,
        in state: GameState,
        catalog: ContentCatalog
    ) -> Bool {
        guard let target = state.entity(withID: targetID) else { return false }
        let enemyOwners = Set(state.players.map { $0.id }).subtracting([target.ownerID])
        for ownerID in enemyOwners.sorted() {
            if hasDetector(ownerID, seeing: target, in: state, catalog: catalog) {
                return true
            }
        }
        return false
    }

    /// 每 tick 刷新隐藏单位的 detectedTicks（按 ID 升序，确定性）。
    public static func advanceOneTick(in state: inout GameState, catalog: ContentCatalog) {
        guard state.map != nil else { return }
        let ids = state.vitals.keys.sorted()
        for id in ids {
            guard var v = state.vitals[id], v.isAlive else { continue }
            if isHidden(id, in: state, catalog: catalog),
               isDetectedByEnemy(id, in: state, catalog: catalog) {
                v.detectedTicks = detectionHoldTicks
            } else if v.detectedTicks > 0 {
                v.detectedTicks -= 1
            }
            state.vitals[id] = v
        }
    }

    private static func manhattan(_ a: GridPosition, _ b: GridPosition) -> Int {
        return abs(a.x - b.x) + abs(a.y - b.y)
    }
}

import Foundation

/// 移动系统：下发移动命令 + 按固定 tick 推进。
/// 与寻路分离（Phase 4 使用确定性 A*），与渲染帧率无关（只被 stepOneTick 驱动）。
/// 纯逻辑、确定性：实体按 ID 升序处理，占格检查复用 SpatialSystem。
public enum MovementSystem {
    /// 下发移动命令：A* 寻路 → 建立 MovementState。不立即改变位置。
    /// - parameter occupancies: 其它实体的占位（用于动态障碍与初始校验，可传空）。
    /// - parameter mapRules: 地图特殊规则；nil 时取 state.activeMapRules。
    /// - parameter isFlying: 空军无视地形通行与地面建筑占格，仅受地图边界约束。
    @discardableResult
    public static func issueMove(
        entityID: EntityID,
        from: GridPosition,
        to: GridPosition,
        speed: Double,
        in state: inout GameState,
        occupancies: [EntityPlacement] = [],
        mapRules: MapRules? = nil,
        isFlying: Bool = false
    ) -> MoveResult {
        guard speed > 0, speed.isFinite else { return .invalidSpeed }
        guard let entity = state.entity(withID: entityID) else { return .entityNotFound }
        guard entity.position == from else { return .invalidStart }
        guard let map = state.map else { return .invalidStart }

        let rules = mapRules ?? state.activeMapRules
        let blocked = isFlying ? Set<GridPosition>() : Set(occupancies.flatMap { $0.occupiedCells })
        let pathResult: PathResult
        if isFlying {
            pathResult = AStarPathfinder.findPath(
                from: from, to: to, in: map,
                passable: { map.isInBounds($0) },
                canStep: { _, _ in true },
                terrainCost: { _ in 1.0 },
                ignoreTerrainPassability: true
            )
        } else {
            pathResult = AStarPathfinder.findPath(
                from: from, to: to, in: map,
                passable: { map.isPassable($0) && !blocked.contains($0) },
                canStep: { a, b in rules.canGroundStep(from: a, to: b, in: map) },
                terrainCost: { $0 == .highGround ? 1.25 : 1.0 }
            )
        }
        switch pathResult {
        case .invalidStart:
            return .invalidStart
        case .invalidGoal:
            return .invalidGoal
        case .noPath:
            return .noPath
        case .path(let fullPath):
            // fullPath 含起点；剩余路径从下一格开始。
            let remaining = Array(fullPath.dropFirst())
            let mv = MovementState(
                entityID: entityID,
                current: from,
                target: to,
                path: remaining,
                speed: speed,
                progress: 0.0,
                status: remaining.isEmpty ? .arrived : .moving
            )
            state.movements[entityID] = mv
            return .issued(path: fullPath)
        }
    }

    /// 推进一个 tick：对所有 moving 状态按速度累积进度，逐格前进。
    /// 每进入下一格前检查地形通行、悬崖/坡道规则与占格冲突；被阻挡则置 blocked 并停止。
    /// Zerg 地面单位在菌毯上按 MapRules.creepSpeedMultiplier 加速。
    public static func advanceOneTick(
        in state: inout GameState,
        occupancies: [EntityPlacement] = [],
        catalog: ContentCatalog? = nil
    ) {
        guard let map = state.map else { return }
        let rules = state.activeMapRules

        // 按实体 ID 升序处理，保证顺序确定。
        let ids = state.movements.keys.sorted()
        for id in ids {
            // Phase 3 状态效果：Lockdown / Maelstrom / Stasis / Burrow 均禁止移动。
            if let vitals = state.vitals[id],
               vitals.lockdownTicks > 0 || vitals.stunTicks > 0 ||
               vitals.stasisTicks > 0 || vitals.burrowed { continue }
            guard var mv = state.movements[id], mv.status == .moving else { continue }

            let entity = state.entity(withID: id)
            let def = entity.flatMap { catalog?.unit($0.typeKey) }
            let isFlying = def?.isFlying ?? false
            let speedMultiplier = isFlying ? 1.0
                : (def.map { rules.groundSpeedMultiplier(for: $0, at: mv.current) } ?? 1.0)
            mv.progress += mv.speed * speedMultiplier

            // 一个 tick 内可能跨越多格（speed > 1），逐格处理。
            while mv.progress >= 1.0, !mv.path.isEmpty {
                let next = mv.path[0]
                if isFlying {
                    guard map.isInBounds(next) else {
                        mv.status = .blocked
                        mv.progress = 0.0
                        break
                    }
                } else {
                    guard rules.canGroundStep(from: mv.current, to: next, in: map) else {
                        mv.status = .blocked
                        mv.progress = 0.0
                        break
                    }
                    // 占格冲突：其它实体已占用该格。
                    let candidate = EntityPlacement(
                        entityID: id, origin: next, footprint: .unit)
                    if SpatialSystem.collides(candidate, with: occupancies, in: map) {
                        mv.status = .blocked
                        mv.progress = 0.0
                        break
                    }
                }
                mv.current = next
                mv.path.removeFirst()
                mv.progress -= 1.0
                state.setEntityPosition(id, to: next)
            }

            if mv.status == .moving && mv.path.isEmpty {
                mv.status = .arrived
                mv.progress = 0.0
            }
            state.movements[id] = mv
        }
    }

    /// 清空某实体的移动状态（如取消移动命令）。
    public static func clear(entityID: EntityID, in state: inout GameState) {
        state.movements.removeValue(forKey: entityID)
    }
}

import Foundation

// MARK: - Phase 5 确定性 AI 控制器

/// 规则驱动的多难度电脑玩家。
/// - 全部决策经 `Simulation` 命令门面下发，与人类玩家走同一条校验链路，不作弊、不直接改状态。
/// - 不使用随机数、系统时间或集合遍历顺序；相同初始状态与 tick 序列必然得到相同结果。
/// - 采集 / 建造 / 生产 / 研究 / 扩张 / 进攻 / 防守六项能力全部由内容表驱动。
public enum AIController {
    /// 为指定玩家启用 AI；重复调用会覆盖其难度并保留统计。
    public static func register(playerID: PlayerID,
                                difficulty: AIDifficulty,
                                in state: inout GameState) {
        if var existing = state.aiStates[playerID] {
            existing.difficulty = difficulty
            state.aiStates[playerID] = existing
        } else {
            state.aiStates[playerID] = AIPlayerState(playerID: playerID, difficulty: difficulty)
        }
    }

    public static func unregister(playerID: PlayerID, in state: inout GameState) {
        state.aiStates.removeValue(forKey: playerID)
    }

    /// 在每个 tick 起始调用（由 Simulation.stepOneTick 驱动）。
    public static func advanceOneTick(in simulation: Simulation) {
        guard simulation.catalog != nil else { return }
        let ids = simulation.state.aiStates.keys.sorted()
        for pid in ids {
            guard var ai = simulation.state.aiStates[pid] else { continue }
            let interval = max(1, ai.difficulty.parameters.decisionIntervalTicks)
            guard simulation.state.tick >= ai.lastDecisionTick + interval else { continue }
            decide(playerID: pid, in: simulation, ai: &ai)
            ai.lastDecisionTick = simulation.state.tick
            simulation.state.aiStates[pid] = ai
        }
    }

    // MARK: - 单玩家决策主流程

    private static func decide(playerID: PlayerID,
                               in sim: Simulation,
                               ai: inout AIPlayerState) {
        guard let catalog = sim.catalog,
              let race = AIBuildPlan.inferRace(for: playerID, in: sim.state, catalog: catalog),
              let plan = AIBuildPlan.for(race, in: catalog) else { return }
        let params = ai.difficulty.parameters
        let state = sim.state

        // 1. 采集：优先把闲置工人分配到矿点/气矿。
        assignIdleWorkers(playerID: playerID, plan: plan, params: params, in: sim, ai: &ai)

        // 2. 防守：基地附近出现敌人时，战斗单位回防并解除进攻姿态。
        let threats = detectThreats(for: playerID, params: params, in: state, catalog: catalog)
        let underThreat = !threats.isEmpty
        if underThreat {
            if ai.posture != .defense { ai.stats.defensesTriggered += 1 }
            ai.posture = .defense
            commandDefense(playerID: playerID, threats: threats, in: sim)
        } else if ai.posture == .defense {
            ai.posture = .economy
        }

        // 3–5. 建造：每个决策 tick 最多下发一条建造指令，优先级为 补给 > 扩张 > 主基地建造顺序。
        if !ensureSupply(playerID: playerID, plan: plan, params: params, in: sim, ai: &ai) {
            if !expandIfNeeded(playerID: playerID, plan: plan, params: params,
                               in: sim, ai: &ai) {
                _ = followBuildOrder(playerID: playerID, plan: plan, params: params,
                                     in: sim, ai: &ai)
            }
        }

        // 6. 生产：工人补员 + 战斗单位训练。
        produceUnits(playerID: playerID, plan: plan, params: params, in: sim, ai: &ai)

        // 7. 研究：中/高难度按顺序研究升级与科技。
        researchUpgrades(playerID: playerID, plan: plan, params: params, in: sim, ai: &ai)

        // 8. 进攻：无本土威胁且兵力达到阈值时，组织一波攻击。
        if !underThreat {
            launchAttack(playerID: playerID, plan: plan, params: params, in: sim, ai: &ai)
        }
    }

    // MARK: - 采集

    private static func assignIdleWorkers(playerID: PlayerID,
                                          plan: AIBuildPlan,
                                          params: AIParameters,
                                          in sim: Simulation,
                                          ai: inout AIPlayerState) {
        let state = sim.state
        guard let catalog = sim.catalog else { return }
        let hasRefinery = ownedEntities(for: playerID, in: state)
            .contains { catalog.unit($0.typeKey)?.isGasRefinery == true }
        let nodeKinds: [UInt64: ResourceKind] = Dictionary(
            uniqueKeysWithValues: state.resourceNodes.map { ($0.id, $0.kind) })

        let workers = ownedEntities(for: playerID, in: state)
            .filter { catalog.unit($0.typeKey)?.isWorker == true && isAlive($0.id, in: state) }
            .sorted { $0.id < $1.id }
        let idle = workers.filter { state.workerStates[$0.id]?.phase == .idle }
        guard !idle.isEmpty else { return }

        let activeWorkers = workers.filter { state.workerStates[$0.id]?.phase != .idle }
        let gasWorkers = activeWorkers.filter { w in
            guard let nid = state.workerStates[w.id]?.nodeID else { return false }
            return nodeKinds[nid] == .gas
        }.count
        let mineralWorkers = activeWorkers.count - gasWorkers
        let desiredGas = hasRefinery
            ? min(params.maxWorkersPerDropoff, max(1, (mineralWorkers + 2) / 3)) : 0

        for worker in idle {
            let wantGas = hasRefinery && gasWorkers < desiredGas
            let kind: ResourceKind = wantGas ? .gas : .mineral
            guard let node = nearestNode(kind: kind, near: worker.position,
                                         in: state) else { continue }
            if sim.issueGather(workerID: worker.id, nodeID: node.id) == .issued {
                ai.stats.gatheringAssignments += 1
            }
        }
    }

    // MARK: - 防守

    private static func detectThreats(for playerID: PlayerID,
                                      params: AIParameters,
                                      in state: GameState,
                                      catalog: ContentCatalog) -> [EntityID] {
        let myBuildings = ownedEntities(for: playerID, in: state)
            .filter { catalog.unit($0.typeKey)?.isBuilding == true }
        guard !myBuildings.isEmpty else { return [] }
        let enemies = state.entities
            .filter { $0.ownerID != playerID && isAlive($0.id, in: state) }
            .sorted { $0.id < $1.id }
            .filter { VisibilitySystem.canTarget(observerOwnerID: playerID,
                                                 targetID: $0.id,
                                                 in: state, catalog: catalog) }
            .filter { aiCanSee($0.id, playerID: playerID, in: state, catalog: catalog) }
        var scored: [(entityID: EntityID, distance: Int)] = []
        for enemy in enemies {
            let nearest = myBuildings.map { manhattan(enemy.position, $0.position) }.min() ?? Int.max
            if nearest <= params.defenseRadius {
                scored.append((enemy.id, nearest))
            }
        }
        return scored.sorted {
            if $0.distance != $1.distance { return $0.distance < $1.distance }
            return $0.entityID < $1.entityID
        }.map { $0.entityID }
    }

    private static func commandDefense(playerID: PlayerID,
                                       threats: [EntityID],
                                       in sim: Simulation) {
        guard let targetID = threats.first,
              let target = sim.state.entity(withID: targetID),
              let catalog = sim.catalog else { return }
        let approach = approachPosition(for: target.position, in: sim)
        commandEngage(unitIDs: combatUnits(for: playerID, in: sim.state, catalog: catalog)
                          .map { $0.id },
                      targetID: targetID, approach: approach, in: sim)
    }

    /// 仅在命令确实变化时重发，避免高频重置移动进度（速度 < 1 格/决策间隔会导致原地踏步）。
    private static func commandEngage(unitIDs: [EntityID],
                                      targetID: EntityID,
                                      approach: GridPosition?,
                                      in sim: Simulation) {
        for uid in unitIDs {
            if sim.state.combatOrders[uid]?.targetID != targetID {
                _ = sim.issueAttack(attackerID: uid, targetID: targetID)
            }
            if let approach = approach {
                let mv = sim.state.movements[uid]
                if mv?.target != approach || mv?.status != .moving {
                    _ = sim.issueMove(entityID: uid, to: approach)
                }
            }
        }
    }

    // MARK: - 补给与建造

    private static func ensureSupply(playerID: PlayerID,
                                     plan: AIBuildPlan,
                                     params: AIParameters,
                                     in sim: Simulation,
                                     ai: inout AIPlayerState) -> Bool {
        let state = sim.state
        guard let catalog = sim.catalog,
              let eco = state.economies[playerID],
              let def = catalog.unit(plan.supplyKey) else { return false }
        let maxUnitSupply = plan.unitPriorities
            .compactMap { catalog.unit($0)?.supply }.max() ?? 1
        guard eco.supplyCap - eco.supplyUsed < maxUnitSupply + 1 else { return false }
        guard !hasPendingConstruction(typeKey: plan.supplyKey, for: playerID, in: state) else { return false }
        guard activeConstructionCount(for: playerID, in: state) < params.maxConcurrentConstruction,
              eco.resources.covers(def.cost),
              let anchor = baseAnchor(for: playerID, in: state, catalog: catalog),
              let position = findBuildPosition(typeKey: plan.supplyKey,
                                               near: anchor.position, in: sim),
              let builder = pickBuilder(for: playerID, near: position, in: sim) else { return false }
        if sim.issueBuild(typeKey: plan.supplyKey, at: position, builderID: builder) == .issued {
            ai.stats.buildingsPlaced += 1
            return true
        }
        return false
    }

    private static func followBuildOrder(playerID: PlayerID,
                                         plan: AIBuildPlan,
                                         params: AIParameters,
                                         in sim: Simulation,
                                         ai: inout AIPlayerState) -> Bool {
        let state = sim.state
        guard let catalog = sim.catalog,
              let eco = state.economies[playerID] else { return false }
        guard activeConstructionCount(for: playerID, in: state) < params.maxConcurrentConstruction else {
            return false
        }
        let ownedTypes = Set(ownedEntities(for: playerID, in: state).map { $0.typeKey })

        for key in plan.buildOrder {
            if !params.allowDefenseBuildings && key == plan.defenseKey { continue }
            guard let def = catalog.unit(key),
                  !ownedTypes.contains(key),
                  !hasPendingConstruction(typeKey: key, for: playerID, in: state),
                  ProductionSystem.prerequisitesMet(def.requires, ownerID: playerID, in: state),
                  eco.resources.minerals >= def.minerals + params.reserveMinerals,
                  eco.resources.gas >= def.gas,
                  let anchor = buildAnchor(for: key, plan: plan, playerID: playerID,
                                           in: state, catalog: catalog),
                  let position = findBuildPosition(typeKey: key, near: anchor, in: sim),
                  let builder = pickBuilder(for: playerID, near: position, in: sim) else { continue }
            if sim.issueBuild(typeKey: key, at: position, builderID: builder) == .issued {
                ai.stats.buildingsPlaced += 1
                return true
            }
        }
        return false
    }

    private static func expandIfNeeded(playerID: PlayerID,
                                       plan: AIBuildPlan,
                                       params: AIParameters,
                                       in sim: Simulation,
                                       ai: inout AIPlayerState) -> Bool {
        guard params.allowExpansion else { return false }
        let state = sim.state
        guard let catalog = sim.catalog,
              let eco = state.economies[playerID],
              let def = catalog.unit(plan.dropoffKey) else { return false }
        let dropoffs = ownedEntities(for: playerID, in: state)
            .filter { $0.typeKey == plan.dropoffKey }
        // 至少拥有一座已建成的主生产力建筑后才开始扩张，避免长期占用施工槽拖慢开局。
        let hasProduction = ownedEntities(for: playerID, in: state).contains { entity in
            plan.buildOrder.contains(entity.typeKey)
        }
        guard hasProduction,
              dropoffs.count < params.maxDropoffs,
              activeConstructionCount(for: playerID, in: state) < params.maxConcurrentConstruction,
              !hasPendingConstruction(typeKey: plan.dropoffKey, for: playerID, in: state),
              eco.resources.minerals >= def.minerals + params.reserveMinerals * 2,
              eco.resources.gas >= def.gas,
              let anchor = baseAnchor(for: playerID, in: state, catalog: catalog) else { return false }

        let candidates = state.resourceNodes
            .filter { $0.kind == .mineral && $0.remaining > 0 }
            .filter { node in
                let minDist = dropoffs.map { manhattan(node.position, $0.position) }.min() ?? 0
                return minDist >= 6
            }
            .sorted {
                let da = manhattan($0.position, anchor.position)
                let db = manhattan($1.position, anchor.position)
                if da != db { return da < db }
                return $0.id < $1.id
            }
        for node in candidates {
            guard let position = findBuildPosition(typeKey: plan.dropoffKey,
                                                   near: node.position, in: sim),
                  let builder = pickBuilder(for: playerID, near: position, in: sim) else { continue }
            if sim.issueBuild(typeKey: plan.dropoffKey, at: position,
                              builderID: builder) == .issued {
                ai.stats.expansionsPlaced += 1
                ai.stats.buildingsPlaced += 1
                return true
            }
        }
        return false
    }

    // MARK: - 生产与研究

    private static func produceUnits(playerID: PlayerID,
                                     plan: AIBuildPlan,
                                     params: AIParameters,
                                     in sim: Simulation,
                                     ai: inout AIPlayerState) {
        let state = sim.state
        guard let catalog = sim.catalog,
              let eco = state.economies[playerID],
              let workerDef = catalog.unit(plan.workerKey) else { return }
        let myEntities = ownedEntities(for: playerID, in: state)
        let dropoffs = myEntities.filter { catalog.unit($0.typeKey)?.isResourceDropoff == true }

        // 工人补员（每个交货建筑独立计算上限）。
        let workerCount = myEntities.filter { catalog.unit($0.typeKey)?.isWorker == true }.count
        if workerCount < params.maxWorkersPerDropoff * dropoffs.count {
            for dropoff in dropoffs where state.productionStates[dropoff.id] == nil {
                guard eco.resources.covers(workerDef.cost),
                      EconomySystem.canUseSupply(workerDef.supply, in: eco) else { continue }
                if sim.issueTrain(typeKey: plan.workerKey, from: dropoff.id) == .issued {
                    ai.stats.unitsTrained += 1
                    break
                }
            }
        }

        // 战斗单位：按建筑 ID 升序、单位优先级顺序训练。
        let producerKeys = Set(plan.unitPriorities.compactMap { catalog.unit($0)?.producedAt })
        let buildings = myEntities.filter { producerKeys.contains($0.typeKey) }
        for building in buildings where state.productionStates[building.id] == nil {
            for key in plan.unitPriorities {
                guard let def = catalog.unit(key),
                      def.producedAt == building.typeKey,
                      ProductionSystem.prerequisitesMet(def.requires, ownerID: playerID, in: state),
                      eco.resources.covers(def.cost),
                      EconomySystem.canUseSupply(def.supply, in: eco) else { continue }
                if sim.issueTrain(typeKey: key, from: building.id) == .issued {
                    ai.stats.unitsTrained += 1
                    break
                }
            }
        }
    }

    private static func researchUpgrades(playerID: PlayerID,
                                         plan: AIBuildPlan,
                                         params: AIParameters,
                                         in sim: Simulation,
                                         ai: inout AIPlayerState) {
        guard params.allowUpgrades,
              sim.state.researchStates[playerID] == nil,
              let catalog = sim.catalog,
              let eco = sim.state.economies[playerID] else { return }
        let tech = sim.state.techState(for: playerID)
        let myTypes = Set(ownedEntities(for: playerID, in: sim.state).map { $0.typeKey })

        for key in plan.upgradePriorities {
            guard let up = catalog.upgrade(key),
                  tech.level(of: key) < up.maxLevel,
                  myTypes.contains(up.building),
                  ProductionSystem.prerequisitesMet(up.requires, ownerID: playerID, in: sim.state),
                  eco.resources.minerals >= up.minerals + params.reserveMinerals,
                  eco.resources.gas >= up.gas,
                  let building = ownedEntities(for: playerID, in: sim.state)
                      .first(where: { $0.typeKey == up.building }) else { continue }
            if sim.issueResearch(upgradeKey: key, playerID: playerID,
                                 buildingID: building.id) == .issued {
                ai.stats.upgradesStarted += 1
                break
            }
        }
    }

    // MARK: - 进攻

    private static func launchAttack(playerID: PlayerID,
                                     plan: AIBuildPlan,
                                     params: AIParameters,
                                     in sim: Simulation,
                                     ai: inout AIPlayerState) {
        let state = sim.state
        guard let catalog = sim.catalog,
              let anchor = baseAnchor(for: playerID, in: state, catalog: catalog) else { return }
        let units = combatUnits(for: playerID, in: state, catalog: catalog)
        guard units.count >= params.attackThreshold else { return }

        let enemies = state.entities
            .filter { $0.ownerID != playerID && isAlive($0.id, in: state) }
            .sorted { $0.id < $1.id }
            .filter { VisibilitySystem.canTarget(observerOwnerID: playerID,
                                                 targetID: $0.id,
                                                 in: state, catalog: catalog) }
            .filter { aiCanSee($0.id, playerID: playerID, in: state, catalog: catalog) }
            .sorted {
                let da = manhattan($0.position, anchor.position)
                let db = manhattan($1.position, anchor.position)
                if da != db { return da < db }
                return $0.id < $1.id
            }
        guard let target = enemies.first else { return }
        let approach = approachPosition(for: target.position, in: sim)
        if ai.posture != .attack {
            ai.attackWaveID += 1
            ai.stats.attacksLaunched += 1
        }
        ai.posture = .attack
        commandEngage(unitIDs: units.map { $0.id },
                      targetID: target.id, approach: approach, in: sim)
    }

    // MARK: - 通用确定性辅助

    private static func ownedEntities(for playerID: PlayerID,
                                      in state: GameState) -> [Entity] {
        return state.entities.filter { $0.ownerID == playerID }.sorted { $0.id < $1.id }
    }

    private static func isAlive(_ id: EntityID, in state: GameState) -> Bool {
        return state.vitals[id]?.isAlive == true
    }

    /// Phase 8（R-26）：AI 仅对可见敌人做防守/进攻决策。
    /// 迷雾关闭时保持 Phase 5 已验收行为不变，避免破坏无迷雾对局。
    private static func aiCanSee(_ id: EntityID, playerID: PlayerID,
                                 in state: GameState,
                                 catalog: ContentCatalog) -> Bool {
        guard state.fogEnabled else { return true }
        return FogOfWarSystem.isEntityVisible(id, to: playerID,
                                              in: state, catalog: catalog)
    }

    private static func combatUnits(for playerID: PlayerID,
                                    in state: GameState,
                                    catalog: ContentCatalog) -> [Entity] {
        return ownedEntities(for: playerID, in: state).filter { entity in
            guard let def = catalog.unit(entity.typeKey),
                  !def.isBuilding, !def.isWorker,
                  def.groundWeapon != nil || def.airWeapon != nil,
                  isAlive(entity.id, in: state),
                  let vitals = state.vitals[entity.id],
                  !vitals.isHallucination else { return false }
            return true
        }
    }

    private static func nearestNode(kind: ResourceKind,
                                    near origin: GridPosition,
                                    in state: GameState) -> ResourceNode? {
        return state.resourceNodes
            .filter { $0.kind == kind && $0.remaining > 0 }
            .sorted {
                let da = manhattan($0.position, origin)
                let db = manhattan($1.position, origin)
                if da != db { return da < db }
                return $0.id < $1.id
            }.first
    }

    private static func baseAnchor(for playerID: PlayerID,
                                   in state: GameState,
                                   catalog: ContentCatalog) -> Entity? {
        return ownedEntities(for: playerID, in: state)
            .first { catalog.unit($0.typeKey)?.isResourceDropoff == true }
            ?? ownedEntities(for: playerID, in: state).first
    }

    private static func buildAnchor(for typeKey: String,
                                    plan: AIBuildPlan,
                                    playerID: PlayerID,
                                    in state: GameState,
                                    catalog: ContentCatalog) -> GridPosition? {
        if typeKey == plan.refineryKey,
           let base = baseAnchor(for: playerID, in: state, catalog: catalog) {
            // 取靠近基地一侧的气矿作为精炼建筑锚点。
            let gasNodes = state.resourceNodes
                .filter { $0.kind == .gas && $0.remaining > 0 }
                .sorted {
                    let da = manhattan($0.position, base.position)
                    let db = manhattan($1.position, base.position)
                    if da != db { return da < db }
                    return $0.id < $1.id
                }
            if let nearestBaseGas = gasNodes.first { return nearestBaseGas.position }
        }
        return baseAnchor(for: playerID, in: state, catalog: catalog)?.position
    }

    private static func activeConstructionCount(for playerID: PlayerID,
                                                in state: GameState) -> Int {
        return state.productionStates.values.filter { ps in
            guard ps.isBuilding, let builderID = ps.builderID else { return false }
            return state.entity(withID: builderID)?.ownerID == playerID
        }.count
    }

    private static func hasPendingConstruction(typeKey: String,
                                               for playerID: PlayerID,
                                               in state: GameState) -> Bool {
        return state.productionStates.values.contains { ps in
            guard ps.isBuilding, ps.typeKey == typeKey,
                  let builderID = ps.builderID else { return false }
            return state.entity(withID: builderID)?.ownerID == playerID
        }
    }

    /// 确定性螺旋选址：按环半径、dx、dy 遍历，校验地形、资源节点与建筑占格。
    private static func findBuildPosition(typeKey: String,
                                          near anchor: GridPosition,
                                          in sim: Simulation) -> GridPosition? {
        guard let catalog = sim.catalog,
              let def = catalog.unit(typeKey),
              let map = sim.state.map else { return nil }
        let occupancies = sim.currentOccupancies(catalog: catalog)
        let nodeCells = Set(sim.state.resourceNodes.map { $0.position })
        let reservedID = sim.state.nextEntityID

        for radius in 1...12 {
            for dy in -radius...radius {
                for dx in -radius...radius {
                    guard max(abs(dx), abs(dy)) == radius else { continue }
                    let origin = GridPosition(x: anchor.x + dx, y: anchor.y + dy)
                    let placement = EntityPlacement(entityID: reservedID,
                                                    origin: origin, footprint: def.footprint)
                    guard SpatialSystem.canPlace(placement, among: occupancies, in: map) else { continue }
                    guard placement.occupiedCells.allSatisfy({ !nodeCells.contains($0) }) else { continue }
                    return origin
                }
            }
        }
        return nil
    }

    /// 选择施工工人：优先闲置，其次离建造点最近的在采工人（建造本身按 buildTicks 自动推进）。
    private static func pickBuilder(for playerID: PlayerID,
                                    near position: GridPosition,
                                    in sim: Simulation) -> EntityID? {
        guard let catalog = sim.catalog else { return nil }
        let workers = ownedEntities(for: playerID, in: sim.state)
            .filter { catalog.unit($0.typeKey)?.isWorker == true && isAlive($0.id, in: sim.state) }
        let idle = workers
            .filter { sim.state.workerStates[$0.id]?.phase == .idle }
            .sorted {
                let da = manhattan($0.position, position)
                let db = manhattan($1.position, position)
                if da != db { return da < db }
                return $0.id < $1.id
            }
        if let first = idle.first { return first.id }
        return workers.sorted {
            let da = manhattan($0.position, position)
            let db = manhattan($1.position, position)
            if da != db { return da < db }
            return $0.id < $1.id
        }.first?.id
    }

    /// 为目标附近寻找可通行且不被建筑占用的接近点，供部队移动与围攻。
    private static func approachPosition(for target: GridPosition,
                                         in sim: Simulation) -> GridPosition? {
        guard let catalog = sim.catalog, let map = sim.state.map else { return nil }
        let occupancies = Set(sim.currentOccupancies(catalog: catalog).flatMap { $0.occupiedCells })
        for radius in 0...3 {
            for dy in -radius...radius {
                for dx in -radius...radius {
                    guard max(abs(dx), abs(dy)) == radius else { continue }
                    let p = GridPosition(x: target.x + dx, y: target.y + dy)
                    guard map.isInBounds(p), map.isPassable(p), !occupancies.contains(p) else { continue }
                    return p
                }
            }
        }
        return nil
    }

    private static func manhattan(_ a: GridPosition, _ b: GridPosition) -> Int {
        return abs(a.x - b.x) + abs(a.y - b.y)
    }
}

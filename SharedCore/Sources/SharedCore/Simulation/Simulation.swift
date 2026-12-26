import Foundation

/// 固定步长模拟框架。
///
/// 设计原则（对应 ENGINE_ARCHITECTURE.md 第 1、3 节）：
/// - 固定 tick：逻辑以 config.tickDuration 为步长推进，与渲染帧率无关。
/// - 确定性：唯一的逻辑推进入口是 `stepOneTick()`，无系统时间/随机源参与。
/// - 可暂停/继续：`isPaused` 控制 `advance` 是否推进。
/// - 可重置：`reset()` 恢复到初始快照（相同初始状态）。
public final class Simulation {
    public let config: GameConfiguration
    /// 初始状态快照，用于 reset（模块内可访问，便于启用/关闭 AI 时同步保留配置）。
    internal var initialState: GameState
    /// 当前状态（对外只读，模块内与 @testable 测试可写）。
    public internal(set) var state: GameState
    /// 是否暂停。暂停时 advance 不推进 tick。
    public private(set) var isPaused: Bool
    /// 时间累积器：把真实经过时间映射为整数个 tick。
    private var accumulator: Double
    /// 静态占位（建筑等）。Phase 2 移动碰撞使用；默认空不破坏 Phase 1 行为。
    public var occupancies: [EntityPlacement]
    /// 内容目录（Phase 3）。nil 时走 Phase 1/2 兼容路径，不启用内容系统。
    public let catalog: ContentCatalog?
    /// 战役/自定义场景静态定义（Phase 6；不进入 GameState 编码，由存档索引重新加载）。
    public internal(set) var scenarioDefinition: ScenarioDefinition?

    public convenience init(config: GameConfiguration, initialState: GameState) {
        self.init(config: config, initialState: initialState, catalog: nil)
    }

    public convenience init(config: GameConfiguration, initialState: GameState,
                            catalog: ContentCatalog?) {
        self.init(config: config, initialState: initialState, catalog: catalog, mapRules: nil)
    }

    /// Phase 4 入口：可显式注入地图特殊规则（或直接写入 initialState.mapRules）。
    public init(config: GameConfiguration, initialState: GameState,
                catalog: ContentCatalog?, mapRules: MapRules?) {
        self.config = config
        var state = initialState
        if let mapRules = mapRules { state.mapRules = mapRules }
        self.initialState = state
        self.state = state
        self.isPaused = false
        self.accumulator = 0.0
        self.occupancies = []
        self.catalog = catalog
    }

    /// 确定性单步：推进恰好一个 tick。这是唯一的逻辑推进入口。
    /// 固定顺序：tick → AI 决策 → 冷却 → 生产/建造/研究 → 可见性/探测 → 运输 → 移动 → 采集 → 战斗 → 技能/状态
    /// → 战争迷雾 → 触发器/任务目标。
    /// catalog 为 nil 时只推进移动（Phase 1/2 路径行为不变）。
    public func stepOneTick() {
        let entitiesBefore: [EntityID: (ownerID: PlayerID, typeKey: String)]?
        if scenarioDefinition != nil {
            var snapshot: [EntityID: (ownerID: PlayerID, typeKey: String)] = [:]
            for e in state.entities {
                snapshot[e.id] = (e.ownerID, e.typeKey)
            }
            entitiesBefore = snapshot
        } else {
            entitiesBefore = nil
        }

        state.tick += 1
        AIController.advanceOneTick(in: self)
        if let catalog = catalog {
            let occ = currentOccupancies(catalog: catalog)
            CombatSystem.tickCooldowns(in: &state)
            _ = ProductionSystem.advanceOneTick(in: &state, catalog: catalog, occupancies: occ)
            VisibilitySystem.advanceOneTick(in: &state, catalog: catalog)
            TransportSystem.advanceOneTick(in: &state, catalog: catalog, occupancies: occ)
            MovementSystem.advanceOneTick(in: &state, occupancies: occ, catalog: catalog)
            MiningSystem.advanceOneTick(in: &state, catalog: catalog, occupancies: occ)
            CombatSystem.advanceOneTick(in: &state, catalog: catalog)
            AbilitySystem.advanceOneTick(in: &state, catalog: catalog)
            FogOfWarSystem.advanceOneTick(in: &state, catalog: catalog)

            if let definition = scenarioDefinition, let before = entitiesBefore {
                // 本 tick 内被 CombatSystem.cleanupDeadEntities 移除的实体即视为被摧毁。
                var deaths: [ScenarioDeath] = []
                for (id, info) in before where state.entity(withID: id) == nil {
                    deaths.append(ScenarioDeath(entityID: id, ownerID: info.ownerID,
                                                typeKey: info.typeKey))
                }
                ScenarioSystem.advanceOneTick(definition: definition,
                                              deaths: deaths.sorted { $0.entityID < $1.entityID },
                                              in: self)
            }
        } else {
            MovementSystem.advanceOneTick(in: &state, occupancies: occupancies)
        }
    }

    func currentOccupancies(catalog: ContentCatalog) -> [EntityPlacement] {
        let dynamic = state.entities.compactMap { entity -> EntityPlacement? in
            guard let def = catalog.unit(entity.typeKey), def.isBuilding else { return nil }
            return EntityPlacement(entityID: entity.id, origin: entity.position,
                                   footprint: def.footprint)
        }
        // 建造中但尚未落地的建筑也占用目标格，避免同 tick 多个建造指令重叠。
        let pending = state.productionStates.values.compactMap { prod -> EntityPlacement? in
            guard prod.isBuilding, let origin = prod.origin,
                  let def = catalog.unit(prod.typeKey), def.isBuilding else { return nil }
            return EntityPlacement(entityID: prod.buildingID,
                                   origin: origin, footprint: def.footprint)
        }
        return (occupancies + dynamic + pending).sorted { $0.entityID < $1.entityID }
    }

    /// 以真实经过时间推进（供渲染循环调用）。
    @discardableResult
    public func advance(elapsedSeconds: Double) -> Int {
        guard !isPaused else { return 0 }
        guard elapsedSeconds.isFinite, elapsedSeconds > 0 else { return 0 }

        accumulator += elapsedSeconds
        let duration = config.tickDuration
        let epsilon = duration * 1e-9
        var advanced = 0
        while accumulator + epsilon >= duration {
            stepOneTick()
            accumulator -= duration
            advanced += 1
        }
        if accumulator < 0 && accumulator > -epsilon {
            accumulator = 0
        }
        return advanced
    }

    /// 确定性地推进指定 tick 数（用于测试与回放）。
    @discardableResult
    public func advance(ticks: Int) -> Int {
        guard !isPaused else { return 0 }
        guard ticks > 0 else { return 0 }
        for _ in 0..<ticks {
            stepOneTick()
        }
        return ticks
    }

    public func pause() { isPaused = true }
    public func resume() { isPaused = false }

    /// 重置到初始快照：状态、tick、累积器全部复位；暂停状态也复位为继续。
    public func reset() {
        state = initialState
        accumulator = 0.0
        isPaused = false
    }

    /// 将当前状态捕获为 `reset()` 基线。
    /// 初始化后通过 spawnEntity / addResourceNode / enableAI 布置场景后调用，确保重置可完整还原。
    public func captureInitialState() {
        initialState = state
    }
}

// MARK: - 命令门面（所有命令只修改状态，不直接推进 tick）

extension Simulation {
    private var requireCatalog: ContentCatalog? { catalog }

    @discardableResult
    public func spawnEntity(typeKey: String, ownerID: PlayerID,
                            position: GridPosition) -> EntityID? {
        guard let catalog = requireCatalog, catalog.unit(typeKey) != nil else { return nil }
        let id = state.addEntity(typeKey: typeKey, ownerID: ownerID, position: position)
        guard ContentBootstrap.registerEntity(id, typeKey: typeKey,
                                              ownerID: ownerID, in: &state, catalog: catalog) else {
            state.removeEntity(id)
            return nil
        }
        return id
    }

    @discardableResult
    public func addResourceNode(kind: ResourceKind, position: GridPosition,
                                remaining: Int) -> UInt64 {
        return state.addResourceNode(kind: kind, position: position, remaining: remaining)
    }

    /// Phase 4：下发移动命令（自动识别空军、悬崖规则与地图规则）。
    @discardableResult
    public func issueMove(entityID: EntityID, to position: GridPosition) -> MoveResult {
        guard let catalog = requireCatalog,
              let entity = state.entity(withID: entityID),
              let def = catalog.unit(entity.typeKey) else { return .entityNotFound }
        return MovementSystem.issueMove(
            entityID: entityID, from: entity.position, to: position,
            speed: ContentBootstrap.effectiveSpeed(for: def, ownerID: entity.ownerID,
                                                   in: state, catalog),
            in: &state, occupancies: currentOccupancies(catalog: catalog),
            mapRules: state.activeMapRules, isFlying: def.isFlying)
    }

    @discardableResult
    public func issueAttack(attackerID: EntityID, targetID: EntityID) -> CombatResult {
        guard let catalog = requireCatalog else { return .invalidAttacker }
        return CombatSystem.issueAttack(attackerID: attackerID, targetID: targetID,
                                        in: &state, catalog: catalog)
    }

    @discardableResult
    public func issueGather(workerID: EntityID, nodeID: UInt64) -> MiningResult {
        guard let catalog = requireCatalog else { return .invalidWorker }
        return MiningSystem.issueGather(workerID: workerID, nodeID: nodeID,
                                        in: &state, catalog: catalog,
                                        occupancies: currentOccupancies(catalog: catalog))
    }

    @discardableResult
    public func issueTrain(typeKey: String, from buildingID: EntityID) -> ProductionResult {
        guard let catalog = requireCatalog else { return .invalidTypeKey }
        return ProductionSystem.issueTrain(typeKey: typeKey, from: buildingID,
                                           in: &state, catalog: catalog)
    }

    @discardableResult
    public func issueBuild(typeKey: String, at origin: GridPosition,
                           builderID: EntityID) -> ProductionResult {
        guard let catalog = requireCatalog else { return .invalidTypeKey }
        let occ = currentOccupancies(catalog: catalog)
        return ProductionSystem.issueBuild(typeKey: typeKey, at: origin,
                                           builderID: builderID, in: &state,
                                           catalog: catalog,
                                           occupancies: occ,
                                           occupancyIndex: OccupancyIndex(occ))
    }

    @discardableResult
    public func issueResearch(upgradeKey: String, playerID: PlayerID,
                              buildingID: EntityID) -> ProductionResult {
        guard let catalog = requireCatalog else { return .invalidTypeKey }
        return ProductionSystem.issueResearch(upgradeKey: upgradeKey, playerID: playerID,
                                              buildingID: buildingID,
                                              in: &state, catalog: catalog)
    }

    @discardableResult
    public func castAbility(abilityKey: String, casterID: EntityID,
                            targetID: EntityID? = nil,
                            at point: GridPosition? = nil) -> AbilityResult {
        guard let catalog = requireCatalog else { return .unknownAbility }
        return AbilitySystem.cast(abilityKey: abilityKey, casterID: casterID,
                                  targetID: targetID, at: point,
                                  in: &state, catalog: catalog)
    }

    /// Phase 4：装载乘客。
    @discardableResult
    public func issueLoad(transportID: EntityID, passengerID: EntityID) -> TransportResult {
        guard let catalog = requireCatalog else { return .invalidTransport }
        return TransportSystem.issueLoad(transportID: transportID, passengerID: passengerID,
                                         in: &state, catalog: catalog)
    }

    /// Phase 4：立即卸载或飞往空投点后自动卸载。
    @discardableResult
    public func issueUnload(transportID: EntityID, at point: GridPosition? = nil) -> TransportResult {
        guard let catalog = requireCatalog else { return .invalidTransport }
        return TransportSystem.issueUnload(transportID: transportID, at: point,
                                         in: &state, catalog: catalog,
                                         occupancies: currentOccupancies(catalog: catalog))
    }

    /// Phase 7：自定义对局初始化玩家经济（平台层按地图出生点布置开局资源）。
    @discardableResult
    public func configureEconomy(playerID: PlayerID, resources: Resources,
                                 supplyCap: Int) -> Bool {
        guard state.player(withID: playerID) != nil else { return false }
        state.economies[playerID] = PlayerEconomy(
            playerID: playerID, resources: resources, supplyCap: max(0, supplyCap))
        return true
    }

    /// Phase 7：停止命令（清除移动/攻击/采集指令，供触控 HUD 使用）。
    @discardableResult
    public func issueStop(entityID: EntityID) -> Bool {
        guard state.entity(withID: entityID) != nil else { return false }
        state.movements.removeValue(forKey: entityID)
        state.combatOrders.removeValue(forKey: entityID)
        if var worker = state.workerStates[entityID] {
            worker.phase = .idle
            worker.nodeID = nil
            worker.ticksLeft = 0
            state.workerStates[entityID] = worker
        }
        return true
    }
}

import Foundation

/// 本 tick 新死亡的实体快照（供触发器 unitDestroyed 与摧毁计数使用）。
public struct ScenarioDeath: Equatable, Sendable {
    public let entityID: EntityID
    public let ownerID: PlayerID
    public let typeKey: String

    public init(entityID: EntityID, ownerID: PlayerID, typeKey: String) {
        self.entityID = entityID
        self.ownerID = ownerID
        self.typeKey = typeKey
    }
}

/// 触发器执行引擎（Phase 6）。
/// 顺序：初始化运行态 → 记录死亡 → 按定义顺序评估触发器（事件 + 条件 + 动作）
/// → 评估任务目标 → 结算胜负。全部命令经 Simulation 门面下发，无随机源。
public enum ScenarioSystem {
    /// 每个 tick 末尾调用一次。
    public static func advanceOneTick(
        definition: ScenarioDefinition,
        deaths: [ScenarioDeath],
        in sim: Simulation
    ) {
        guard let catalog = sim.catalog else { return }
        ensureScenarioState(definition, in: sim)
        guard var scenario = sim.state.scenarioState, scenario.status == .running else { return }

        // 1. 记录本 tick 死亡（按 entityID 升序，确定性）。
        for death in deaths.sorted(by: { $0.entityID < $1.entityID }) {
            scenario.addDestroyed(playerID: death.ownerID, typeKey: death.typeKey)
        }
        sim.state.scenarioState = scenario

        // 2. 按触发器定义顺序执行（加载器保证按 id 升序）。
        for trigger in definition.triggers {
            guard var scenario = sim.state.scenarioState, scenario.status == .running else { break }
            var runtime = scenario.triggerState(trigger.id)
            if trigger.once && runtime.firedCount > 0 { continue }
            let evaluation = evaluateEvent(trigger.event, runtime: runtime,
                                           deaths: deaths, in: sim.state, catalog: catalog)
            guard evaluation.fired else { continue }
            guard conditionsSatisfied(trigger.conditions, in: sim.state,
                                      catalog: catalog) else { continue }

            runtime.firedCount += 1
            runtime.lastFiredTick = sim.state.tick
            if let entered = evaluation.enteredUnitIDs {
                var merged = runtime.enteredUnitIDs
                merged.append(contentsOf: entered)
                runtime.enteredUnitIDs = PlayerVisionState.sortedUniqueInts(merged)
            }
            scenario.updateTriggerState(runtime)
            sim.state.scenarioState = scenario

            executeActions(trigger.actions, definition: definition, in: sim)
        }

        // 3. 任务目标与胜负结算。
        _ = ObjectiveSystem.evaluate(definition: definition,
                                     in: &sim.state, catalog: catalog)
    }

    /// 初始化场景运行态（若不存在）。
    public static func ensureScenarioState(_ definition: ScenarioDefinition,
                                           in sim: Simulation) {
        guard sim.state.scenarioState == nil else { return }
        sim.state.scenarioState = ScenarioState(
            scenarioID: definition.id,
            triggerStates: definition.triggers.map { TriggerRuntimeState(triggerID: $0.id) },
            objectives: definition.objectives.map { ObjectiveState(id: $0.id) }
        )
    }

    // MARK: - 事件判定

    private struct EventEvaluation {
        let fired: Bool
        let enteredUnitIDs: [EntityID]?
    }

    private static func evaluateEvent(
        _ event: TriggerEvent,
        runtime: TriggerRuntimeState,
        deaths: [ScenarioDeath],
        in state: GameState,
        catalog: ContentCatalog
    ) -> EventEvaluation {
        let tick = state.tick
        switch event {
        case .onStart:
            return EventEvaluation(fired: runtime.firedCount == 0 && tick <= 1,
                                   enteredUnitIDs: nil)

        case .onTick(let interval, let offset):
            guard interval > 0, tick >= UInt64(max(0, offset)) else {
                return EventEvaluation(fired: false, enteredUnitIDs: nil)
            }
            let elapsed = tick - UInt64(max(0, offset))
            return EventEvaluation(fired: elapsed % UInt64(interval) == 0,
                                   enteredUnitIDs: nil)

        case .unitEnteredRegion(let playerID, let region, let filter):
            let candidates = state.entities
                .filter { entity in
                    guard state.vitals[entity.id]?.isAlive == true,
                          region.contains(entity.position),
                          !runtime.enteredUnitIDs.contains(entity.id) else { return false }
                    if let playerID = playerID, entity.ownerID != playerID { return false }
                    if let filter = filter, !filter.matches(entity, catalog: catalog) {
                        return false
                    }
                    return true
                }
                .sorted { $0.id < $1.id }
            return EventEvaluation(fired: !candidates.isEmpty,
                                   enteredUnitIDs: candidates.map { $0.id })

        case .unitDestroyed(let ownerID, let typeKey):
            let matched = deaths.contains { death in
                if let ownerID = ownerID, death.ownerID != ownerID { return false }
                if let typeKey = typeKey, death.typeKey != typeKey { return false }
                return true
            }
            return EventEvaluation(fired: matched, enteredUnitIDs: nil)

        case .resourcesReached(let playerID, let minerals, let gas):
            guard let eco = state.economies[playerID] else {
                return EventEvaluation(fired: false, enteredUnitIDs: nil)
            }
            if let m = minerals, eco.resources.minerals < m {
                return EventEvaluation(fired: false, enteredUnitIDs: nil)
            }
            if let g = gas, eco.resources.gas < g {
                return EventEvaluation(fired: false, enteredUnitIDs: nil)
            }
            return EventEvaluation(fired: true, enteredUnitIDs: nil)

        case .unitCountReached(let playerID, let count, let typeKey, let includeBuildings):
            let n = ObjectiveSystem.aliveEntities(of: playerID, in: state, catalog: catalog)
                .filter { e in
                    if let typeKey = typeKey, e.typeKey != typeKey { return false }
                    if !includeBuildings, catalog.unit(e.typeKey)?.isBuilding == true {
                        return false
                    }
                    return true
                }.count
            return EventEvaluation(fired: n >= count, enteredUnitIDs: nil)
        }
    }

    // MARK: - 条件判定

    private static func conditionsSatisfied(
        _ conditions: [TriggerCondition],
        in state: GameState,
        catalog: ContentCatalog
    ) -> Bool {
        let scenario = state.scenarioState
        for condition in conditions {
            switch condition {
            case .timeAtLeast(let ticks):
                guard state.tick >= ticks else { return false }

            case .playerResources(let playerID, let minerals, let gas):
                guard let eco = state.economies[playerID] else { return false }
                if let m = minerals, eco.resources.minerals < m { return false }
                if let g = gas, eco.resources.gas < g { return false }

            case .unitCount(let playerID, let atLeast, let typeKey, let includeBuildings):
                let n = ObjectiveSystem.aliveEntities(of: playerID, in: state, catalog: catalog)
                    .filter { e in
                        if let typeKey = typeKey, e.typeKey != typeKey { return false }
                        if !includeBuildings, catalog.unit(e.typeKey)?.isBuilding == true {
                            return false
                        }
                        return true
                    }.count
                guard n >= atLeast else { return false }

            case .flagEquals(let key, let value):
                guard scenario?.flagValue(key) == value else { return false }

            case .objectiveCompleted(let id):
                guard scenario?.objectiveState(id)?.status == .completed else { return false }

            case .allEnemiesDestroyed(let playerID):
                guard state.tick > 0 else { return false }
                let others = state.players.map { $0.id }.filter { $0 != playerID }
                let alive = others.contains { owner in
                    !ObjectiveSystem.aliveEntities(of: owner, in: state,
                                                   catalog: catalog).isEmpty
                }
                guard !alive else { return false }

            case .positionVisible(let playerID, let position):
                guard FogOfWarSystem.isPositionVisible(position, to: playerID,
                                                       in: state) else { return false }
            }
        }
        return true
    }

    // MARK: - 动作执行

    private static func executeActions(
        _ actions: [TriggerAction],
        definition: ScenarioDefinition,
        in sim: Simulation
    ) {
        for action in actions {
            switch action {
            case .setFlag(let key, let value):
                mutateScenario(in: sim) { $0.setFlag(key, value: value) }

            case .grantResources(let playerID, let minerals, let gas):
                if sim.state.economies[playerID] == nil {
                    sim.state.economies[playerID] = PlayerEconomy(playerID: playerID)
                }
                if var eco = sim.state.economies[playerID] {
                    _ = EconomySystem.add(Resources(minerals: max(0, minerals),
                                                    gas: max(0, gas)), to: &eco)
                    sim.state.economies[playerID] = eco
                }

            case .spawnUnit(let typeKey, let ownerID, let position):
                _ = sim.spawnEntity(typeKey: typeKey, ownerID: ownerID, position: position)

            case .message(let text):
                mutateScenario(in: sim) {
                    $0.appendMessage(tick: sim.state.tick, text: text)
                }

            case .completeObjective(let id):
                mutateScenario(in: sim) { scenario in
                    let os = scenario.objectiveState(id) ?? ObjectiveState(id: id)
                    var done = os
                    done.status = .completed
                    done.completedAtTick = sim.state.tick
                    scenario.setObjective(done)
                }

            case .failObjective(let id):
                mutateScenario(in: sim) { scenario in
                    let os = scenario.objectiveState(id) ?? ObjectiveState(id: id)
                    var failed = os
                    failed.status = .failed
                    scenario.setObjective(failed)
                }

            case .declareVictory(let playerID):
                if playerID == definition.humanPlayerID {
                    mutateScenario(in: sim) { scenario in
                        guard scenario.status == .running else { return }
                        scenario.status = .victory
                        scenario.appendMessage(tick: sim.state.tick,
                                               text: definition.victoryMessage)
                    }
                }

            case .declareDefeat(let playerID):
                if playerID == definition.humanPlayerID {
                    mutateScenario(in: sim) { scenario in
                        guard scenario.status == .running else { return }
                        scenario.status = .defeat
                        scenario.appendMessage(tick: sim.state.tick,
                                               text: definition.defeatMessage)
                    }
                }

            case .revealRegion(let playerID, let region):
                FogOfWarSystem.revealRegion(region, to: playerID, in: &sim.state)
            }
        }
    }

    private static func mutateScenario(in sim: Simulation,
                                       _ body: (inout ScenarioState) -> Void) {
        guard var scenario = sim.state.scenarioState else { return }
        body(&scenario)
        sim.state.scenarioState = scenario
    }
}

extension PlayerVisionState {
    /// 升序去重整数序列（触发器 enteredUnitIDs 用）。
    static func sortedUniqueInts(_ values: [EntityID]) -> [EntityID] {
        var seen = Set<EntityID>()
        var out: [EntityID] = []
        for v in values where seen.insert(v).inserted { out.append(v) }
        return out.sorted()
    }
}

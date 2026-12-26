import Foundation

/// 任务目标评估（Phase 6）。
/// 每 tick 在触发器执行之后评估一次，按目标 id 升序，保证确定性。
public enum ObjectiveSystem {
    /// 评估全部目标并返回是否产生状态变化。
    @discardableResult
    public static func evaluate(
        definition: ScenarioDefinition,
        in state: inout GameState,
        catalog: ContentCatalog
    ) -> Bool {
        guard state.tick > 0, var scenario = state.scenarioState,
              scenario.status == .running else { return false }
        let before = scenario
        let sortedDefs = definition.objectives.sorted { $0.id < $1.id }
        for obj in sortedDefs {
            var os = scenario.objectiveState(obj.id) ?? ObjectiveState(id: obj.id)
            guard os.status == .active else { continue }
            let result = evaluateKind(obj.kind, state: os, in: state, catalog: catalog)
            if let progress = result.progress {
                os.progress = progress
            }
            if result.satisfied {
                os.status = .completed
                os.completedAtTick = state.tick
            }
            scenario.setObjective(os)
        }
        // 胜负结算：全部必选目标完成 → 胜利；任一必选目标失败 → 失败。
        let required = sortedDefs.filter { $0.isRequired }
        if !required.isEmpty && required.allSatisfy({
            scenario.objectiveState($0.id)?.status == .completed
        }) {
            scenario.status = .victory
            scenario.appendMessage(tick: state.tick, text: definition.victoryMessage)
        } else if required.contains(where: {
            scenario.objectiveState($0.id)?.status == .failed
        }) {
            scenario.status = .defeat
            scenario.appendMessage(tick: state.tick, text: definition.defeatMessage)
        }
        state.scenarioState = scenario
        return scenario != before
    }

    private struct Evaluation {
        let satisfied: Bool
        let progress: UInt64?
    }

    private static func evaluateKind(
        _ kind: ObjectiveKind,
        state os: ObjectiveState,
        in state: GameState,
        catalog: ContentCatalog
    ) -> Evaluation {
        switch kind {
        case .destroyAllOf(let playerID):
            return Evaluation(satisfied: aliveEntities(of: playerID, in: state,
                                                       catalog: catalog).isEmpty,
                              progress: nil)

        case .destroyUnitType(let playerID, let typeKey, let count):
            let destroyed = UInt64(max(0, state.scenarioState?.destroyedCount(
                playerID: playerID, typeKey: typeKey) ?? 0))
            return Evaluation(satisfied: destroyed >= UInt64(max(0, count)),
                              progress: destroyed)

        case .surviveTicks(let ticks):
            return Evaluation(satisfied: state.tick >= ticks,
                              progress: min(state.tick, ticks))

        case .collectResources(let playerID, let minerals, let gas):
            guard let eco = state.economies[playerID] else {
                return Evaluation(satisfied: false, progress: nil)
            }
            if let m = minerals, eco.resources.minerals < m {
                return Evaluation(satisfied: false, progress: nil)
            }
            if let g = gas, eco.resources.gas < g {
                return Evaluation(satisfied: false, progress: nil)
            }
            return Evaluation(satisfied: true, progress: nil)

        case .controlRegion(let playerID, let region, let holdTicks):
            let present = aliveEntities(of: playerID, in: state, catalog: catalog)
                .contains { region.contains($0.position) }
            let progress = present ? os.progress + 1 : 0
            return Evaluation(satisfied: present && progress >= UInt64(max(0, holdTicks)),
                              progress: progress)

        case .haveUnits(let playerID, let count, let typeKey, let includeBuildings):
            let n = aliveEntities(of: playerID, in: state, catalog: catalog)
                .filter { e in
                    if let typeKey = typeKey, e.typeKey != typeKey { return false }
                    if !includeBuildings, catalog.unit(e.typeKey)?.isBuilding == true {
                        return false
                    }
                    return true
                }.count
            return Evaluation(satisfied: n >= count, progress: nil)
        }
    }

    /// 统计某玩家存活实体，按 ID 升序。
    public static func aliveEntities(
        of playerID: PlayerID,
        in state: GameState,
        catalog: ContentCatalog
    ) -> [Entity] {
        return state.entities
            .filter { $0.ownerID == playerID && state.vitals[$0.id]?.isAlive == true }
            .sorted { $0.id < $1.id }
    }
}

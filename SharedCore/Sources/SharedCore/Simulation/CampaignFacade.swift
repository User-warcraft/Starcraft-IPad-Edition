import Foundation

/// Simulation 的战役/迷雾命令扩展（Phase 6）。
extension Simulation {
    /// 绑定战役关卡定义并初始化场景运行态。
    /// 应在实体与资源布置完成后调用；会同步初始快照，使 reset 还原到关卡开局。
    public func attachScenario(_ definition: ScenarioDefinition,
                               fogEnabled: Bool? = nil) {
        scenarioDefinition = definition
        let fog = fogEnabled ?? state.fogEnabled
        state.fogEnabled = fog
        initialState.fogEnabled = fog
        let fresh = ScenarioState(
            scenarioID: definition.id,
            triggerStates: definition.triggers.map { TriggerRuntimeState(triggerID: $0.id) },
            objectives: definition.objectives.map { ObjectiveState(id: $0.id) }
        )
        state.scenarioState = fresh
        initialState.scenarioState = fresh
        captureInitialState()
    }

    /// 刷新当前初始视野（不推进 tick）。开局/读档后首次渲染前调用，
    /// 避免迷雾开启时首帧因 visionStates 尚未计算而全黑。
    public func refreshVisibility() {
        guard let catalog = catalog else { return }
        FogOfWarSystem.advanceOneTick(in: &state, catalog: catalog)
    }

    /// 指定玩家当前能否看到某格。
    public func isPositionVisible(_ position: GridPosition, to playerID: PlayerID) -> Bool {
        return FogOfWarSystem.isPositionVisible(position, to: playerID, in: state)
    }

    /// 指定玩家是否已探索某格（含灰区）。
    public func isPositionExplored(_ position: GridPosition, to playerID: PlayerID) -> Bool {
        return FogOfWarSystem.isPositionExplored(position, to: playerID, in: state)
    }

    /// 指定玩家当前能否看到某实体（迷雾 + 隐形/探测）。
    public func isEntityVisible(_ entityID: EntityID, to playerID: PlayerID) -> Bool {
        guard let catalog = catalog else { return false }
        return FogOfWarSystem.isEntityVisible(entityID, to: playerID,
                                              in: state, catalog: catalog)
    }
}

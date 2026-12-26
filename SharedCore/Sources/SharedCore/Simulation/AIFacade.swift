import Foundation

/// Simulation 的 AI 命令扩展：启用/关闭电脑玩家，与人类玩家共用同一套命令门面。
extension Simulation {
    /// 为指定玩家启用 AI 控制器（同步写入初始快照，reset 后仍保持配置）。
    public func enableAI(playerID: PlayerID, difficulty: AIDifficulty) {
        AIController.register(playerID: playerID, difficulty: difficulty, in: &state)
        AIController.register(playerID: playerID, difficulty: difficulty, in: &initialState)
    }

    /// 关闭指定玩家的 AI 控制器（已下发的命令保留，reset 后同样不启用）。
    public func disableAI(playerID: PlayerID) {
        AIController.unregister(playerID: playerID, in: &state)
        AIController.unregister(playerID: playerID, in: &initialState)
    }

    /// 当前 AI 玩家状态（只读）。
    public func aiState(for playerID: PlayerID) -> AIPlayerState? {
        return state.aiStates[playerID]
    }
}

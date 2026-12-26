import Foundation

/// 单位移动状态机。
public enum MoveStatus: String, Codable, Equatable, Sendable {
    case idle      // 无移动命令
    case moving    // 正在沿路径移动
    case arrived   // 已到达目标
    case blocked   // 被障碍/占位阻挡而停止
}

/// 单个实体的移动状态。数据全部值类型，可确定性序列化。
public struct MovementState: Codable, Equatable, Sendable {
    public internal(set) var entityID: EntityID
    /// 当前所在格（与 Entity.position 同步）。
    public internal(set) var current: GridPosition
    /// 最终目标格。
    public internal(set) var target: GridPosition
    /// 剩余路径（不含当前格，首元素为下一格）。
    public internal(set) var path: [GridPosition]
    /// 每 tick 前进的格数（速度配置，必须 > 0）。
    public internal(set) var speed: Double
    /// 向 path 首格前进的进度 [0, 1)。
    public internal(set) var progress: Double
    public internal(set) var status: MoveStatus

    public init(
        entityID: EntityID,
        current: GridPosition,
        target: GridPosition,
        path: [GridPosition],
        speed: Double,
        progress: Double = 0.0,
        status: MoveStatus = .moving
    ) {
        self.entityID = entityID
        self.current = current
        self.target = target
        self.path = path
        self.speed = speed
        self.progress = progress
        self.status = status
    }
}

/// 下发移动命令的结果。
public enum MoveResult: Equatable, Sendable {
    case issued(path: [GridPosition])   // 成功，含完整路径（起点→终点）
    case noPath                         // 地图可达性不足
    case invalidStart
    case invalidGoal
    case invalidSpeed
    case entityNotFound

    public var isSuccess: Bool {
        if case .issued = self { return true }
        return false
    }
}

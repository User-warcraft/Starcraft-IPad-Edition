import Foundation

// MARK: - Phase 5 AI 难度与参数（策略参数，不含单位/建筑数值）

/// 电脑玩家难度等级。三档均使用相同的确定性决策管线，仅策略参数不同，不作弊、不使用随机源。
public enum AIDifficulty: String, Codable, Equatable, Sendable {
    case easy
    case medium
    case hard

    public var parameters: AIParameters {
        switch self {
        case .easy:
            return AIParameters(
                decisionIntervalTicks: 60,
                maxWorkersPerDropoff: 6,
                maxDropoffs: 1,
                attackThreshold: 10,
                defenseRadius: 6,
                maxConcurrentConstruction: 1,
                reserveMinerals: 100,
                allowExpansion: false,
                allowUpgrades: false,
                allowDefenseBuildings: false
            )
        case .medium:
            return AIParameters(
                decisionIntervalTicks: 25,
                maxWorkersPerDropoff: 9,
                maxDropoffs: 2,
                attackThreshold: 6,
                defenseRadius: 8,
                maxConcurrentConstruction: 1,
                reserveMinerals: 60,
                allowExpansion: true,
                allowUpgrades: true,
                allowDefenseBuildings: true
            )
        case .hard:
            return AIParameters(
                decisionIntervalTicks: 10,
                maxWorkersPerDropoff: 12,
                maxDropoffs: 3,
                attackThreshold: 4,
                defenseRadius: 10,
                maxConcurrentConstruction: 2,
                reserveMinerals: 40,
                allowExpansion: true,
                allowUpgrades: true,
                allowDefenseBuildings: true
            )
        }
    }
}

/// 难度对应的行为参数。所有数值都是策略节奏参数，具体单位/建筑数值仍由 Data/content/*.json 驱动。
public struct AIParameters: Codable, Equatable, Sendable {
    public let decisionIntervalTicks: UInt64
    public let maxWorkersPerDropoff: Int
    public let maxDropoffs: Int
    /// 发动一次进攻所需的最少战斗单位数。
    public let attackThreshold: Int
    /// 基地受威胁判定半径（曼哈顿距离，相对于任一己方建筑）。
    public let defenseRadius: Int
    public let maxConcurrentConstruction: Int
    /// 建造/研究时保留给生产与补给的矿物缓冲。
    public let reserveMinerals: Int
    public let allowExpansion: Bool
    public let allowUpgrades: Bool
    public let allowDefenseBuildings: Bool

    public init(decisionIntervalTicks: UInt64,
                maxWorkersPerDropoff: Int,
                maxDropoffs: Int,
                attackThreshold: Int,
                defenseRadius: Int,
                maxConcurrentConstruction: Int,
                reserveMinerals: Int,
                allowExpansion: Bool,
                allowUpgrades: Bool,
                allowDefenseBuildings: Bool) {
        self.decisionIntervalTicks = decisionIntervalTicks
        self.maxWorkersPerDropoff = maxWorkersPerDropoff
        self.maxDropoffs = maxDropoffs
        self.attackThreshold = attackThreshold
        self.defenseRadius = defenseRadius
        self.maxConcurrentConstruction = maxConcurrentConstruction
        self.reserveMinerals = reserveMinerals
        self.allowExpansion = allowExpansion
        self.allowUpgrades = allowUpgrades
        self.allowDefenseBuildings = allowDefenseBuildings
    }
}

/// AI 当前姿态（供 HUD / 测试观察）。
public enum AIPosture: String, Codable, Equatable, Sendable {
    case economy
    case defense
    case attack
}

/// AI 行为统计（确定性，进入 GameState 编码，便于回放与验收）。
public struct AIStats: Codable, Equatable, Sendable {
    public var gatheringAssignments: Int
    public var buildingsPlaced: Int
    public var unitsTrained: Int
    public var upgradesStarted: Int
    public var expansionsPlaced: Int
    public var attacksLaunched: Int
    public var defensesTriggered: Int

    public init(gatheringAssignments: Int = 0,
                buildingsPlaced: Int = 0,
                unitsTrained: Int = 0,
                upgradesStarted: Int = 0,
                expansionsPlaced: Int = 0,
                attacksLaunched: Int = 0,
                defensesTriggered: Int = 0) {
        self.gatheringAssignments = gatheringAssignments
        self.buildingsPlaced = buildingsPlaced
        self.unitsTrained = unitsTrained
        self.upgradesStarted = upgradesStarted
        self.expansionsPlaced = expansionsPlaced
        self.attacksLaunched = attacksLaunched
        self.defensesTriggered = defensesTriggered
    }
}

/// 单个 AI 玩家的持久化决策状态。值类型，自带 playerID，按 ID 有序编码。
public struct AIPlayerState: Codable, Equatable, Sendable {
    public let playerID: PlayerID
    public var difficulty: AIDifficulty
    public var lastDecisionTick: UInt64
    public var posture: AIPosture
    public var attackWaveID: Int
    public var stats: AIStats

    public init(playerID: PlayerID, difficulty: AIDifficulty,
                lastDecisionTick: UInt64 = 0,
                posture: AIPosture = .economy,
                attackWaveID: Int = 0,
                stats: AIStats = AIStats()) {
        self.playerID = playerID
        self.difficulty = difficulty
        self.lastDecisionTick = lastDecisionTick
        self.posture = posture
        self.attackWaveID = attackWaveID
        self.stats = stats
    }
}

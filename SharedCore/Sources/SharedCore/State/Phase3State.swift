import Foundation

// MARK: - Phase 3 模拟状态数据结构
// 所有字段均为值类型且自带稳定 ID；GameState 以有序数组编码，保证字节级确定性。

/// 实体生命/护盾/能量与状态计时。
public struct EntityVitals: Codable, Equatable, Sendable {
    public let entityID: EntityID
    /// 生命值用 Double 以精确表示 0.5 点伤害规则（0.5 可二进制精确表示）。
    public var hp: Double
    public var maxHp: Double
    public var shields: Double
    public var maxShields: Double
    public var energy: Double
    /// Defensive Matrix 吸收护盾值（无护甲、全伤害类型 100%）。
    public var matrixShield: Double
    public var matrixTicks: Int
    public var stimTicks: Int
    public var lockdownTicks: Int
    public var irradiateTicks: Int
    public var irradiateDamage: Int
    /// 武器攻击冷却剩余 tick。
    public var attackCooldown: Int
    /// 技能冷却剩余 tick。
    public var abilityCooldown: Int
    // MARK: Phase 3 全三族状态效果
    /// Maelstrom 眩晕（无法移动/攻击/施法，不无敌）。
    public var stunTicks: Int
    /// Stasis Field 冻结（无法行动且无敌、不可被选中）。
    public var stasisTicks: Int
    /// Ensnare 减速与冷却延长。
    public var ensnareTicks: Int
    /// Plague 持续伤害剩余 tick 与总伤害。
    public var plagueTicks: Int
    public var plagueDamage: Int
    /// Dark Swarm 保护（免疫远程攻击）。
    public var darkSwarmTicks: Int
    /// Disruption Web 压制（地面单位/建筑无法攻击）。
    public var disruptionWebTicks: Int
    /// Parasite 视野附着剩余 tick。
    public var parasiteTicks: Int
    /// 是否已潜地（Burrow）。
    public var burrowed: Bool
    /// 幻象剩余 tick / 是否为幻象。
    public var hallucinationTicks: Int
    public var isHallucination: Bool
    /// Psionic Storm 剩余 tick 与每次伤害（每 30 tick 触发一次）。
    public var stormTicks: Int
    public var stormDamage: Int
    /// 临时单位寿命（Broodling / Hallucination）。
    public var lifespanTicks: Int
    // MARK: Phase 4 隐形与探测
    /// 是否处于隐形状态（技能隐形或永久隐形）。
    public var cloaked: Bool
    /// 被探测单位发现的剩余 tick（离开探测范围后短暂保留）。
    public var detectedTicks: Int
    public var isAlive: Bool

    public init(entityID: EntityID, hp: Int, maxHp: Int, shields: Int = 0,
                energy: Int = 0, maxShields: Int? = nil) {
        self.entityID = entityID
        self.hp = Double(hp)
        self.maxHp = Double(maxHp)
        self.shields = Double(shields)
        self.maxShields = Double(maxShields ?? shields)
        self.energy = Double(energy)
        self.matrixShield = 0
        self.matrixTicks = 0
        self.stimTicks = 0
        self.lockdownTicks = 0
        self.irradiateTicks = 0
        self.irradiateDamage = 0
        self.attackCooldown = 0
        self.abilityCooldown = 0
        self.stunTicks = 0
        self.stasisTicks = 0
        self.ensnareTicks = 0
        self.plagueTicks = 0
        self.plagueDamage = 0
        self.darkSwarmTicks = 0
        self.disruptionWebTicks = 0
        self.parasiteTicks = 0
        self.burrowed = false
        self.hallucinationTicks = 0
        self.isHallucination = false
        self.stormTicks = 0
        self.stormDamage = 0
        self.lifespanTicks = 0
        self.cloaked = false
        self.detectedTicks = 0
        self.isAlive = true
    }
}

public enum ResourceKind: String, Codable, Equatable, Sendable {
    case mineral
    case gas
}

/// 地图上的资源节点。remaining 为剩余储量，耗尽后工人不再采集。
public struct ResourceNode: Codable, Equatable, Sendable {
    public let id: UInt64
    public let kind: ResourceKind
    public let position: GridPosition
    public var remaining: Int

    public init(id: UInt64, kind: ResourceKind, position: GridPosition, remaining: Int) {
        self.id = id
        self.kind = kind
        self.position = position
        self.remaining = remaining
    }
}

public enum WorkerPhase: String, Codable, Equatable, Sendable {
    case idle
    case movingToResource
    case harvesting
    case returning
}

/// 工人采集循环状态（前往资源点 → 采集 → 返回交货点）。
public struct WorkerState: Codable, Equatable, Sendable {
    public let entityID: EntityID
    public var phase: WorkerPhase
    public var nodeID: UInt64?
    public var cargoMinerals: Int
    public var cargoGas: Int
    /// 当前阶段剩余 tick（采集耗时 / 交货耗时）。
    public var ticksLeft: Int

    public init(entityID: EntityID, phase: WorkerPhase = .idle,
                nodeID: UInt64? = nil, cargoMinerals: Int = 0,
                cargoGas: Int = 0, ticksLeft: Int = 0) {
        self.entityID = entityID
        self.phase = phase
        self.nodeID = nodeID
        self.cargoMinerals = cargoMinerals
        self.cargoGas = cargoGas
        self.ticksLeft = ticksLeft
    }
}

/// 生产建筑或建造中的建筑进度。
public struct ProductionState: Codable, Equatable, Sendable {
    /// 生产建筑的实体 ID，或建造中建筑的预分配实体 ID。
    public let buildingID: EntityID
    public var typeKey: String
    public var remainingTicks: Int
    public var totalTicks: Int
    public var isBuilding: Bool
    /// 建造完成时的落点（仅 isBuilding == true 使用）。
    public var origin: GridPosition?
    /// 建造者工人 ID（仅 isBuilding == true 使用）。
    public var builderID: EntityID?

    public init(buildingID: EntityID, typeKey: String, remainingTicks: Int,
                totalTicks: Int, isBuilding: Bool = false,
                origin: GridPosition? = nil, builderID: EntityID? = nil) {
        self.buildingID = buildingID
        self.typeKey = typeKey
        self.remainingTicks = remainingTicks
        self.totalTicks = totalTicks
        self.isBuilding = isBuilding
        self.origin = origin
        self.builderID = builderID
    }
}

/// 玩家科技研究进度（每玩家同时一项）。
public struct ResearchState: Codable, Equatable, Sendable {
    public let playerID: PlayerID
    public var upgradeKey: String
    public var remainingTicks: Int
    public var totalTicks: Int

    public init(playerID: PlayerID, upgradeKey: String,
                remainingTicks: Int, totalTicks: Int) {
        self.playerID = playerID
        self.upgradeKey = upgradeKey
        self.remainingTicks = remainingTicks
        self.totalTicks = totalTicks
    }
}

/// 升级等级记录（按 key 有序存储）。
public struct UpgradeRecord: Codable, Equatable, Sendable {
    public let key: String
    public var level: Int

    public init(key: String, level: Int) {
        self.key = key
        self.level = level
    }
}

/// 玩家已完成的升级/科技。数组有序，保证编码确定性。
public struct PlayerTechState: Codable, Equatable, Sendable {
    public let playerID: PlayerID
    public var levels: [UpgradeRecord]
    public var completedTechs: [String]

    public init(playerID: PlayerID, levels: [UpgradeRecord] = [],
                completedTechs: [String] = []) {
        self.playerID = playerID
        self.levels = levels
        self.completedTechs = completedTechs
    }

    public func level(of key: String) -> Int {
        return levels.first { $0.key == key }?.level ?? 0
    }

    public func hasTech(_ key: String) -> Bool {
        return completedTechs.contains(key) || level(of: key) > 0
    }

    public mutating func addLevel(of key: String) {
        if let idx = levels.firstIndex(where: { $0.key == key }) {
            levels[idx].level += 1
        } else {
            levels.append(UpgradeRecord(key: key, level: 1))
            levels.sort { $0.key < $1.key }
        }
        if !completedTechs.contains(key) {
            completedTechs.append(key)
            completedTechs.sort()
        }
    }

    public mutating func completeTech(_ key: String) {
        if !completedTechs.contains(key) {
            completedTechs.append(key)
            completedTechs.sort()
        }
    }
}

/// 攻击命令：攻击者锁定目标。
public struct CombatOrder: Codable, Equatable, Sendable {
    public let entityID: EntityID
    public let targetID: EntityID

    public init(entityID: EntityID, targetID: EntityID) {
        self.entityID = entityID
        self.targetID = targetID
    }
}

import Foundation

// MARK: - Phase 3 数据驱动内容定义
// 所有具体单位/建筑/升级/技能数值均来自 Data/content/*.json，不硬编码在模拟逻辑中。
// 数值来源见 Documentation/PHASE3_DATA_SOURCES.md。

public enum Race: String, Codable, Equatable, Sendable {
    case terran, zerg, protoss
}

/// 单位体型，用于伤害倍率矩阵。
public enum UnitSize: String, Codable, Equatable, Sendable {
    case small, medium, large

    /// 建筑在伤害计算中视为 Large。
    public static let buildingSize: UnitSize = .large
}

/// 伤害类型（已核实：Concussive / Normal / Explosive）。
public enum DamageType: String, Codable, Equatable, Sendable {
    case normal, concussive, explosive

    /// 体型倍率。护盾始终 100%，不走此表。
    public func multiplier(vs size: UnitSize) -> Double {
        switch self {
        case .normal:
            return 1.0
        case .concussive:
            switch size {
            case .small: return 1.0
            case .medium: return 0.5
            case .large: return 0.25
            }
        case .explosive:
            switch size {
            case .small: return 0.5
            case .medium: return 0.75
            case .large: return 1.0
            }
        }
    }
}

/// 武器规格。cooldownTicks / range 均以 tick 与网格格为单位。
public struct WeaponSpec: Codable, Equatable, Sendable {
    public let damage: Int
    public let type: DamageType
    public let cooldownTicks: Int
    public let range: Int
    /// 溅射半径（格）；0 表示无溅射。
    public let splashRadius: Int
    /// 每级对应武器升级的伤害加成。
    public let upgradeStep: Int

    public init(damage: Int, type: DamageType, cooldownTicks: Int, range: Int,
                splashRadius: Int = 0, upgradeStep: Int = 1) {
        self.damage = damage
        self.type = type
        self.cooldownTicks = cooldownTicks
        self.range = range
        self.splashRadius = splashRadius
        self.upgradeStep = upgradeStep
    }
}

/// 单位/建筑的数据定义。通过 `typeKey` 与 Entity 关联。
public struct UnitDefinition: Codable, Equatable, Sendable {
    public let key: String
    public let race: Race
    public let name: String
    public let isBuilding: Bool
    public let isWorker: Bool
    public let isMechanical: Bool
    public let isFlying: Bool
    public let isDetector: Bool
    /// 永久隐形（如 Dark Templar），无需施法或消耗能量。
    public let isPermanentCloak: Bool
    /// 占用人口（单位）；建筑为 0。
    public let supply: Int
    /// 提供的人口上限（仅建筑，如 Supply Depot +8、Command Center +10）。
    public let providesSupply: Int
    public let minerals: Int
    public let gas: Int
    /// 建造/训练所需 tick 数（tickHz=30 时，1 秒 = 30 tick）。
    public let buildTicks: Int
    public let hp: Int
    public let armor: Int
    public let shields: Int
    public let size: UnitSize
    public let footprint: Footprint
    /// 每 tick 移动格数（0 表示不可移动）。
    public let speed: Double
    public let sight: Int
    public let groundWeapon: WeaponSpec?
    public let airWeapon: WeaponSpec?
    /// 生产该单位的建筑 key（单位为必填，建筑为建造者 key）。
    public let producedAt: String?
    /// 科技/建筑前置 key 列表。
    public let requires: [String]
    /// 可用技能 key 列表。
    public let abilities: [String]
    public let energyMax: Int
    /// 运输占用格数（0 表示不可装载）。
    public let cargoSlots: Int
    /// 是否为资源交货建筑（Command Center / Nexus / Hatchery 等）。
    public let isResourceDropoff: Bool
    /// 是否为气体采集前置建筑（Refinery / Assimilator / Extractor）。
    public let isGasRefinery: Bool

    public init(
        key: String, race: Race = .terran, name: String,
        isBuilding: Bool = false, isWorker: Bool = false,
        isMechanical: Bool = false, isFlying: Bool = false, isDetector: Bool = false,
        isPermanentCloak: Bool = false,
        supply: Int = 0, providesSupply: Int = 0,
        minerals: Int = 0, gas: Int = 0, buildTicks: Int = 0,
        hp: Int = 1, armor: Int = 0, shields: Int = 0,
        size: UnitSize = .small, footprint: Footprint = .unit,
        speed: Double = 0, sight: Int = 0,
        groundWeapon: WeaponSpec? = nil, airWeapon: WeaponSpec? = nil,
        producedAt: String? = nil, requires: [String] = [], abilities: [String] = [],
        energyMax: Int = 0, cargoSlots: Int = 0,
        isResourceDropoff: Bool = false, isGasRefinery: Bool = false
    ) {
        self.key = key
        self.race = race
        self.name = name
        self.isBuilding = isBuilding
        self.isWorker = isWorker
        self.isMechanical = isMechanical
        self.isFlying = isFlying
        self.isDetector = isDetector
        self.isPermanentCloak = isPermanentCloak
        self.supply = supply
        self.providesSupply = providesSupply
        self.minerals = minerals
        self.gas = gas
        self.buildTicks = buildTicks
        self.hp = hp
        self.armor = armor
        self.shields = shields
        self.size = size
        self.footprint = footprint
        self.speed = speed
        self.sight = sight
        self.groundWeapon = groundWeapon
        self.airWeapon = airWeapon
        self.producedAt = producedAt
        self.requires = requires
        self.abilities = abilities
        self.energyMax = energyMax
        self.cargoSlots = cargoSlots
        self.isResourceDropoff = isResourceDropoff
        self.isGasRefinery = isGasRefinery
    }

    public var cost: Resources {
        return Resources(minerals: minerals, gas: gas)
    }

    public var effectiveSize: UnitSize {
        return isBuilding ? .large : size
    }
}

/// 升级/科技效果类别。具体数值由数据表与 UpgradeSystem 共同解释。
public enum UpgradeEffect: String, Codable, Equatable, Sendable {
    // Terran
    case infantryWeapons, infantryArmor
    case vehicleWeapons, vehiclePlating
    case shipWeapons, shipPlating
    case buildingArmor
    case marineRange
    case stimPack, yamatoGun, empShockwave, lockdown, irradiate
    case siegeTech, spiderMines, cloakingField, ionThrusters
    // Protoss
    case protossGroundWeapons, protossGroundArmor, protossAirWeapons, protossAirArmor
    case protossPlasmaShields, protossLegEnhancements, protossSingularityCharge
    case psionicStorm, hallucination, maelstrom, mindControl, disruptionWeb, recall, stasisField
    // Zerg
    case zergMeleeAttacks, zergMissileAttacks, zergFlyerAttacks
    case zergCarapace, zergFlyerCarapace
    case zergMetabolicBoost, zergAdrenalGlands, zergMuscularAugments
    case zergGroovedSpines, zergAnabolicSynthesis, zergChitinousPlating
    case burrow, consume, plague, lurkerAspect, ensnare, spawnBroodling
}

/// 升级/科技定义。
public struct UpgradeDefinition: Codable, Equatable, Sendable {
    public let key: String
    public let name: String
    public let race: Race
    public let minerals: Int
    public let gas: Int
    public let researchTicks: Int
    public let building: String
    public let requires: [String]
    public let maxLevel: Int
    public let effect: UpgradeEffect

    public init(key: String, name: String, race: Race = .terran,
                minerals: Int, gas: Int, researchTicks: Int,
                building: String, requires: [String] = [],
                maxLevel: Int = 1, effect: UpgradeEffect) {
        self.key = key
        self.name = name
        self.race = race
        self.minerals = minerals
        self.gas = gas
        self.researchTicks = researchTicks
        self.building = building
        self.requires = requires
        self.maxLevel = maxLevel
        self.effect = effect
    }

    public var cost: Resources {
        return Resources(minerals: minerals, gas: gas)
    }
}

/// 技能效果类别。
public enum AbilityEffect: String, Codable, Equatable, Sendable {
    // Terran / Protoss（Phase 4 隐形）
    case cloak
    // Terran
    case stimPack, empShockwave, lockdown, defensiveMatrix, yamatoCannon, irradiate, siegeMode
    // Protoss
    case psionicStorm, hallucination, maelstrom, mindControl, feedback, recall
    case stasisField, disruptionWeb
    // Zerg
    case burrow, consume, darkSwarm, ensnare, parasite, plague, spawnBroodling
}

/// 技能定义。
public struct AbilityDefinition: Codable, Equatable, Sendable {
    public let key: String
    public let name: String
    public let energy: Int
    public let cooldownTicks: Int
    public let range: Int
    public let radius: Int
    public let durationTicks: Int
    public let requiredTech: String?
    public let effect: AbilityEffect
    /// 施法自身 HP 代价（Stim Pack）。
    public let hpCost: Int
    /// 技能直接伤害（Yamato Cannon / Irradiate）。
    public let damage: Int

    public init(key: String, name: String, energy: Int = 0, cooldownTicks: Int = 0,
                range: Int = 0, radius: Int = 0, durationTicks: Int = 0,
                requiredTech: String? = nil, effect: AbilityEffect,
                hpCost: Int = 0, damage: Int = 0) {
        self.key = key
        self.name = name
        self.energy = energy
        self.cooldownTicks = cooldownTicks
        self.range = range
        self.radius = radius
        self.durationTicks = durationTicks
        self.requiredTech = requiredTech
        self.effect = effect
        self.hpCost = hpCost
        self.damage = damage
    }
}

/// 静态内容目录（不进入 GameState 编码；由 Simulation 持有，确定性来自固定 JSON）。
public struct ContentCatalog: Equatable, Sendable {
    public let units: [String: UnitDefinition]
    public let upgrades: [String: UpgradeDefinition]
    public let abilities: [String: AbilityDefinition]

    public init(units: [String: UnitDefinition],
                upgrades: [String: UpgradeDefinition],
                abilities: [String: AbilityDefinition]) {
        self.units = units
        self.upgrades = upgrades
        self.abilities = abilities
    }

    public func unit(_ key: String) -> UnitDefinition? { units[key] }
    public func upgrade(_ key: String) -> UpgradeDefinition? { upgrades[key] }
    public func ability(_ key: String) -> AbilityDefinition? { abilities[key] }
}

public enum ContentError: Error, Equatable, CustomStringConvertible {
    case duplicateKey(String)
    case invalidNumber(String, Int)
    case missingReference(String, String)
    case validationFailed(String)

    public var description: String {
        switch self {
        case .duplicateKey(let k): return "内容 key 重复: \(k)"
        case .invalidNumber(let f, let v): return "内容数值非法: \(f)=\(v)"
        case .missingReference(let owner, let ref): return "\(owner) 引用了不存在的内容: \(ref)"
        case .validationFailed(let d): return "内容校验失败: \(d)"
        }
    }
}

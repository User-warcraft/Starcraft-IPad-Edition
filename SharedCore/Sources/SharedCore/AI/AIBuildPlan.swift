import Foundation

// MARK: - Phase 5 三族建造规划（策略键位；所有数值仍来自内容表）

/// 按种族组织的 AI 策略键位表。
/// 这里只声明"建什么、造什么、研究什么"的顺序，不复制任何单位/建筑数值；
/// 所有合法性（前置、成本、占地、人口）均由 ContentCatalog / ProductionSystem 校验。
public struct AIBuildPlan: Equatable, Sendable {
    public let race: Race
    public let workerKey: String
    /// 补给建筑 key（Zerg 为 Hatchery，兼具扩张与补给）。
    public let supplyKey: String
    /// 资源交货建筑 key（扩张目标）。
    public let dropoffKey: String
    public let refineryKey: String
    public let defenseKey: String
    /// 建造顺序（不含补给建筑；补给由 AI 按人口缺口动态补齐）。
    public let buildOrder: [String]
    /// 可训练战斗单位优先级。
    public let unitPriorities: [String]
    /// 可研究升级/科技优先级。
    public let upgradePriorities: [String]

    public init(race: Race, workerKey: String, supplyKey: String,
                dropoffKey: String, refineryKey: String, defenseKey: String,
                buildOrder: [String], unitPriorities: [String],
                upgradePriorities: [String]) {
        self.race = race
        self.workerKey = workerKey
        self.supplyKey = supplyKey
        self.dropoffKey = dropoffKey
        self.refineryKey = refineryKey
        self.defenseKey = defenseKey
        self.buildOrder = buildOrder
        self.unitPriorities = unitPriorities
        self.upgradePriorities = upgradePriorities
    }

    /// 从内容目录构建指定种族的 AI 策略；滤除内容表中不存在的键，保证自定义内容表也能安全运行。
    public static func `for`(_ race: Race, in catalog: ContentCatalog) -> AIBuildPlan? {
        let spec: (worker: String, supply: String, dropoff: String, refinery: String,
                   defense: String, build: [String], units: [String], upgrades: [String])
        switch race {
        case .terran:
            spec = (
                "terran_scv", "terran_supply_depot", "terran_command_center",
                "terran_refinery", "terran_bunker",
                ["terran_barracks", "terran_refinery", "terran_academy",
                 "terran_engineering_bay", "terran_bunker", "terran_factory",
                 "terran_armory", "terran_starport"],
                ["terran_marine", "terran_firebat", "terran_vulture",
                 "terran_siege_tank", "terran_goliath", "terran_wraith",
                 "terran_battlecruiser"],
                ["terran_infantry_weapons_1", "terran_infantry_armor_1",
                 "terran_stim_pack", "terran_u238_shells",
                 "terran_vehicle_weapons_1", "terran_infantry_weapons_2",
                 "terran_vehicle_plating_1", "terran_ship_weapons_1"]
            )
        case .protoss:
            spec = (
                "protoss_probe", "protoss_pylon", "protoss_nexus",
                "protoss_assimilator", "protoss_photon_cannon",
                ["protoss_pylon", "protoss_gateway", "protoss_assimilator",
                 "protoss_cybernetics_core", "protoss_forge",
                 "protoss_photon_cannon", "protoss_robotics_facility",
                 "protoss_stargate"],
                ["protoss_zealot", "protoss_dragoon", "protoss_reaver",
                 "protoss_corsair", "protoss_dark_templar", "protoss_scout",
                 "protoss_arbiter"],
                ["protoss_ground_weapons_1", "protoss_plasma_shields_1",
                 "protoss_leg_enhancements", "protoss_ground_armor_1",
                 "protoss_singularity_charge", "protoss_ground_weapons_2",
                 "protoss_air_weapons_1"]
            )
        case .zerg:
            spec = (
                "zerg_drone", "zerg_hatchery", "zerg_hatchery",
                "zerg_extractor", "zerg_sunken_colony",
                ["zerg_spawning_pool", "zerg_extractor", "zerg_creep_colony",
                 "zerg_hydralisk_den", "zerg_evolution_chamber",
                 "zerg_sunken_colony", "zerg_lair", "zerg_spire",
                 "zerg_queens_nest"],
                ["zerg_zergling", "zerg_hydralisk", "zerg_mutalisk",
                 "zerg_ultralisk", "zerg_guardian", "zerg_devourer"],
                ["zerg_melee_attacks_1", "zerg_carapace_1",
                 "zerg_metabolic_boost", "zerg_missile_attacks_1",
                 "zerg_grooved_spines", "zerg_muscular_augments",
                 "zerg_melee_attacks_2", "zerg_flyer_attacks_1"]
            )
        }
        guard catalog.unit(spec.worker)?.isWorker == true,
              catalog.unit(spec.supply)?.isBuilding == true,
              catalog.unit(spec.dropoff)?.isResourceDropoff == true,
              catalog.unit(spec.refinery)?.isGasRefinery == true,
              catalog.unit(spec.defense)?.isBuilding == true else { return nil }
        return AIBuildPlan(
            race: race, workerKey: spec.worker, supplyKey: spec.supply,
            dropoffKey: spec.dropoff, refineryKey: spec.refinery,
            defenseKey: spec.defense,
            buildOrder: spec.build.filter { catalog.unit($0)?.isBuilding == true },
            unitPriorities: spec.units.filter { catalog.unit($0)?.producedAt != nil },
            upgradePriorities: spec.upgrades.filter { catalog.upgrade($0) != nil }
        )
    }

    /// 从玩家已有实体推断种族（按实体数量最多者，平局按 typeKey 字典序）。
    public static func inferRace(for playerID: PlayerID,
                                 in state: GameState,
                                 catalog: ContentCatalog) -> Race? {
        var counts: [Race: Int] = [:]
        for entity in state.entities where entity.ownerID == playerID {
            if let def = catalog.unit(entity.typeKey) {
                counts[def.race, default: 0] += 1
            }
        }
        return counts.keys.sorted { a, b in
            if counts[a] != counts[b] { return counts[a]! > counts[b]! }
            return a.rawValue < b.rawValue
        }.first
    }
}

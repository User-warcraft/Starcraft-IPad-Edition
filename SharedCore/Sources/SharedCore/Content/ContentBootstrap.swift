import Foundation

/// 内容目录与 GameState 之间的桥接：注册实体、查询升级加成。
public enum ContentBootstrap {
    /// 用数据定义注册一个已存在于 state.entities 中的实体（创建 vitals、工人状态、人口/供给）。
    /// 人口不足时返回 false 且不修改任何状态。
    @discardableResult
    public static func registerEntity(
        _ id: EntityID,
        typeKey: String,
        ownerID: PlayerID,
        in state: inout GameState,
        catalog: ContentCatalog
    ) -> Bool {
        guard let def = catalog.unit(typeKey), state.entity(withID: id) != nil else { return false }
        guard state.vitals[id] == nil else { return false }

        if state.economies[ownerID] == nil {
            // 未显式配置经济的新阵营仍应可正常登场（默认人口上限 200，避免 0 上限导致生成失败）。
            state.economies[ownerID] = PlayerEconomy(playerID: ownerID,
                                                     supplyUsed: 0, supplyCap: 200)
        }
        if def.supply > 0 {
            guard EconomySystem.canUseSupply(def.supply, in: state.economies[ownerID]!) else {
                return false
            }
            do {
                try EconomySystem.consumeSupply(def.supply, in: &state.economies[ownerID]!)
            } catch {
                return false
            }
        }
        if def.providesSupply > 0 {
            var eco = state.economies[ownerID]!
            let newCap = eco.supplyCap + def.providesSupply
            guard EconomySystem.setSupplyCap(newCap, in: &eco) else { return false }
            state.economies[ownerID] = eco
        }

        state.vitals[id] = EntityVitals(entityID: id, hp: def.hp, maxHp: def.hp,
                                        shields: def.shields, energy: def.energyMax)
        state.vitals[id]?.cloaked = def.isPermanentCloak
        if def.isBuilding {
            var tech = state.techState(for: ownerID)
            tech.completeTech(def.key)
            state.techStates[ownerID] = tech
        }
        if def.isWorker {
            state.workerStates[id] = WorkerState(entityID: id)
        }
        return true
    }

    /// 一次性注册所有当前实体（供从外部构造初始状态时调用）。
    /// 返回成功注册的数量；人口不足的实体会被跳过。
    @discardableResult
    public static func registerAllEntities(
        in state: inout GameState,
        catalog: ContentCatalog
    ) -> Int {
        var count = 0
        for entity in state.entities where state.vitals[entity.id] == nil {
            if registerEntity(entity.id, typeKey: entity.typeKey,
                              ownerID: entity.ownerID, in: &state, catalog: catalog) {
                count += 1
            }
        }
        return count
    }

    /// 武器升级等级（按单位类别选择对应升级线）。
    public static func weaponLevel(
        for def: UnitDefinition,
        ownerID: PlayerID,
        in state: GameState,
        catalog: ContentCatalog
    ) -> Int {
        if def.isBuilding { return 0 }
        let effect: UpgradeEffect
        switch def.race {
        case .terran:
            if def.isFlying { effect = .shipWeapons }
            else if def.isMechanical { effect = .vehicleWeapons }
            else { effect = .infantryWeapons }
        case .protoss:
            effect = def.isFlying ? .protossAirWeapons : .protossGroundWeapons
        case .zerg:
            if def.isFlying { effect = .zergFlyerAttacks }
            else if let gw = def.groundWeapon, gw.range <= 1 { effect = .zergMeleeAttacks }
            else { effect = .zergMissileAttacks }
        }
        return level(for: effect, ownerID: ownerID, in: state, catalog: catalog)
    }

    /// 护甲升级等级。
    public static func armorLevel(
        for def: UnitDefinition,
        ownerID: PlayerID,
        in state: GameState,
        catalog: ContentCatalog
    ) -> Int {
        if def.isBuilding { return 0 }
        let effect: UpgradeEffect
        switch def.race {
        case .terran:
            if def.isFlying { effect = .shipPlating }
            else if def.isMechanical { effect = .vehiclePlating }
            else { effect = .infantryArmor }
        case .protoss:
            effect = def.isFlying ? .protossAirArmor : .protossGroundArmor
        case .zerg:
            effect = def.isFlying ? .zergFlyerCarapace : .zergCarapace
        }
        return level(for: effect, ownerID: ownerID, in: state, catalog: catalog)
    }

    /// 护盾护甲等级（Protoss 用；Terran 为 0）。
    public static func shieldArmorLevel(
        ownerID: PlayerID,
        in state: GameState,
        catalog: ContentCatalog
    ) -> Int {
        return directLevel(of: "protoss_shield_armor", ownerID: ownerID, in: state, catalog: catalog)
    }

    /// 指定效果的累计等级。
    public static func level(
        for effect: UpgradeEffect?,
        ownerID: PlayerID,
        in state: GameState,
        catalog: ContentCatalog
    ) -> Int {
        guard let effect = effect else { return 0 }
        let tech = state.techState(for: ownerID)
        var total = 0
        for record in tech.levels {
            if let up = catalog.upgrade(record.key), up.effect == effect {
                total += record.level
            }
        }
        return total
    }

    /// 指定升级 key 的等级。
    public static func directLevel(
        of key: String,
        ownerID: PlayerID,
        in state: GameState,
        catalog: ContentCatalog
    ) -> Int {
        return state.techState(for: ownerID).level(of: key)
    }

    /// 武器升级后的实际伤害。
    public static func effectiveDamage(
        _ weapon: WeaponSpec,
        for def: UnitDefinition,
        ownerID: PlayerID,
        in state: GameState,
        catalog: ContentCatalog
    ) -> Int {
        let lv = weaponLevel(for: def, ownerID: ownerID, in: state, catalog: catalog)
        return weapon.damage + lv * weapon.upgradeStep
    }

    /// 有效护甲（基础 + 升级）。
    public static func effectiveArmor(
        for def: UnitDefinition,
        ownerID: PlayerID,
        in state: GameState,
        catalog: ContentCatalog
    ) -> Int {
        var armor = def.armor + armorLevel(for: def, ownerID: ownerID, in: state, catalog: catalog)
        if def.key == "zerg_ultralisk" {
            armor += 2 * directLevel(of: "zerg_chitinous_plating", ownerID: ownerID, in: state, catalog: catalog)
        }
        return armor
    }

    /// 有效射程（Marine U-238 +1；Dragoon Singularity Charge +2；Hydralisk Grooved Spines +1）。
    public static func effectiveRange(
        _ weapon: WeaponSpec,
        for def: UnitDefinition,
        ownerID: PlayerID,
        in state: GameState,
        catalog: ContentCatalog
    ) -> Int {
        let tech = state.techState(for: ownerID)
        if def.key == "terran_marine", tech.hasTech("terran_u238_shells") {
            return weapon.range + 1
        }
        if def.key == "protoss_dragoon", tech.hasTech("protoss_singularity_charge") {
            return weapon.range + 2
        }
        if def.key == "zerg_hydralisk", tech.hasTech("zerg_grooved_spines") {
            return weapon.range + 1
        }
        return weapon.range
    }

    /// 有效移动速度（速度升级按 1.5 倍近似，Phase 4 精确校准）。
    public static func effectiveSpeed(
        for def: UnitDefinition,
        ownerID: PlayerID,
        in state: GameState,
        _ catalog: ContentCatalog? = nil
    ) -> Double {
        let tech = state.techState(for: ownerID)
        let key: String?
        switch def.key {
        case "protoss_zealot": key = "protoss_leg_enhancements"
        case "zerg_zergling": key = "zerg_metabolic_boost"
        case "zerg_hydralisk": key = "zerg_muscular_augments"
        case "zerg_ultralisk": key = "zerg_anabolic_synthesis"
        default: key = nil
        }
        if let key = key, tech.hasTech(key) { return def.speed * 1.5 }
        return def.speed
    }
}

import Foundation

public enum AbilityResult: Error, Equatable, CustomStringConvertible {
    case cast
    case invalidCaster
    case unknownAbility
    case abilityUnavailable
    case missingTech
    case insufficientEnergy
    case insufficientHp
    case insufficientSupply
    case invalidTarget
    case outOfRange
    case onCooldown

    public var description: String {
        switch self {
        case .cast: return "技能施放成功"
        case .invalidCaster: return "施法者无效"
        case .unknownAbility: return "未知技能"
        case .abilityUnavailable: return "单位不能使用此技能"
        case .missingTech: return "技能前置科技未研究"
        case .insufficientEnergy: return "能量不足"
        case .insufficientHp: return "生命值不足"
        case .insufficientSupply: return "人口不足"
        case .invalidTarget: return "目标无效"
        case .outOfRange: return "目标超出射程"
        case .onCooldown: return "技能冷却中"
        }
    }
}

/// 技能系统：能量消耗、前置科技、射程与三族全部技能的真实效果。
/// 数值来自 Data/content/{terran,protoss,zerg}.json（来源见 PHASE3_DATA_SOURCES.md）。
public enum AbilitySystem {
    /// 每 tick 能量回复（近似原版 1.05 能量/秒）。
    public static let energyRegenPerTick = 0.035
    /// Defensive Matrix 固定吸收量（已核实 250）。
    public static let defensiveMatrixAmount = 250.0
    /// Consume 每次牺牲获得能量（已核实 50）。
    public static let consumeEnergyGain = 50.0
    /// 能量型隐形单位的每秒能量消耗（Ghost 约 1.25/秒；30Hz 下每 tick 1.25/30）。
    public static let cloakEnergyDrainPerTick = 1.25 / 30.0

    @discardableResult
    public static func cast(
        abilityKey: String,
        casterID: EntityID,
        targetID: EntityID? = nil,
        at point: GridPosition? = nil,
        in state: inout GameState,
        catalog: ContentCatalog
    ) -> AbilityResult {
        guard let caster = state.entity(withID: casterID),
              var cv = state.vitals[casterID], cv.isAlive,
              let cDef = catalog.unit(caster.typeKey) else { return .invalidCaster }
        guard let ab = catalog.ability(abilityKey) else { return .unknownAbility }
        guard cDef.abilities.contains(abilityKey) else { return .abilityUnavailable }
        guard cv.lockdownTicks == 0, cv.stunTicks == 0, cv.stasisTicks == 0 else {
            return .abilityUnavailable
        }
        guard cv.abilityCooldown <= 0 else { return .onCooldown }
        if let tech = ab.requiredTech {
            guard state.techState(for: caster.ownerID).hasTech(tech) else { return .missingTech }
        }
        guard cv.energy >= Double(ab.energy) else { return .insufficientEnergy }
        if ab.hpCost > 0 {
            let cost = cDef.key == "terran_firebat" ? 20 : ab.hpCost
            guard cv.hp > Double(cost) else { return .insufficientHp }
            cv.hp -= Double(cost)
        }

        // 确定目标位置
        let effectPoint: GridPosition?
        if let tid = targetID {
            guard let target = state.entity(withID: tid),
                  state.vitals[tid]?.isAlive == true,
                  state.vitals[tid]?.stasisTicks == 0,
                  VisibilitySystem.canTarget(observerOwnerID: caster.ownerID,
                                             targetID: tid, in: state, catalog: catalog) else {
                return .invalidTarget
            }
            effectPoint = target.position
        } else {
            effectPoint = point
        }
        if let p = effectPoint, ab.range > 0 {
            guard manhattan(caster.position, p) <= ab.range else { return .outOfRange }
        }

        switch ab.effect {
        // MARK: - Phase 4 隐形（Terran Ghost/Wraith、Protoss Arbiter）
        case .cloak:
            if ab.radius > 0 {
                // 区域隐形（Arbiter）：切换范围内友方非建筑单位（含自身）的隐形状态。
                let targetCloak = !cv.cloaked
                let allyIDs = state.entities.compactMap { e -> EntityID? in
                    guard e.ownerID == caster.ownerID,
                          let def = catalog.unit(e.typeKey), !def.isBuilding,
                          state.vitals[e.id]?.isAlive == true,
                          manhattan(e.position, caster.position) <= ab.radius else { return nil }
                    return e.id
                }.sorted()
                guard !allyIDs.isEmpty else { return .invalidTarget }
                for id in allyIDs {
                    state.vitals[id]?.cloaked = targetCloak
                }
                cv.cloaked = targetCloak
            } else {
                cv.cloaked = !cv.cloaked
            }

        // MARK: - Terran
        case .stimPack:
            cv.stimTicks = ab.durationTicks

        case .defensiveMatrix:
            guard let tid = targetID,
                  let target = state.entity(withID: tid),
                  let tDef = catalog.unit(target.typeKey), !tDef.isBuilding,
                  var tv = state.vitals[tid] else { return .invalidTarget }
            tv.matrixShield = defensiveMatrixAmount
            tv.matrixTicks = ab.durationTicks
            state.vitals[tid] = tv

        case .lockdown:
            guard let tid = targetID,
                  let target = state.entity(withID: tid),
                  let tDef = catalog.unit(target.typeKey),
                  tDef.isMechanical && !tDef.isBuilding,
                  var tv = state.vitals[tid] else { return .invalidTarget }
            tv.lockdownTicks = ab.durationTicks
            state.vitals[tid] = tv

        case .yamatoCannon:
            guard let tid = targetID,
                  let target = state.entity(withID: tid),
                  target.ownerID != caster.ownerID,
                  let tDef = catalog.unit(target.typeKey),
                  var tv = state.vitals[tid] else { return .invalidTarget }
            let targetArmor = ContentBootstrap.effectiveArmor(
                for: tDef, ownerID: target.ownerID, in: state, catalog: catalog)
            let result = DamageRules.apply(
                rawDamage: ab.damage, type: .explosive,
                targetSize: tDef.effectiveSize, armor: targetArmor,
                shields: tv.shields,
                shieldArmor: ContentBootstrap.shieldArmorLevel(
                    ownerID: target.ownerID, in: state, catalog: catalog),
                matrixShield: tv.matrixShield
            )
            applyDamage(result, to: &tv)
            state.vitals[tid] = tv

        case .empShockwave:
            guard let center = effectPoint else { return .invalidTarget }
            for id in state.vitals.keys.sorted() where id != casterID {
                guard let other = state.entity(withID: id),
                      manhattan(other.position, center) <= ab.radius,
                      var ov = state.vitals[id],
                      canAffect(id, casterOwnerID: caster.ownerID, in: state, catalog: catalog) else { continue }
                ov.shields = 0
                ov.energy = 0
                ov.matrixShield = 0
                ov.matrixTicks = 0
                // EMP 冲击波会显形隐形与潜地单位（Brood War 规则）。
                ov.cloaked = false
                ov.burrowed = false
                ov.detectedTicks = VisibilitySystem.detectionHoldTicks
                state.vitals[id] = ov
            }

        case .irradiate:
            guard let center = effectPoint else { return .invalidTarget }
            for id in state.vitals.keys.sorted() {
                guard let other = state.entity(withID: id),
                      let oDef = catalog.unit(other.typeKey),
                      !oDef.isMechanical && !oDef.isBuilding,
                      manhattan(other.position, center) <= ab.radius,
                      var ov = state.vitals[id],
                      canAffect(id, casterOwnerID: caster.ownerID, in: state, catalog: catalog) else { continue }
                ov.irradiateTicks = ab.durationTicks
                ov.irradiateDamage = ab.damage
                state.vitals[id] = ov
            }

        case .siegeMode:
            let newKey = cDef.key == "terran_siege_tank"
                ? "terran_siege_tank_siege" : "terran_siege_tank"
            state.setEntityTypeKey(casterID, to: newKey)
            cv.stimTicks = 0
            cv.attackCooldown = 0

        // MARK: - Protoss
        case .psionicStorm:
            guard let center = effectPoint else { return .invalidTarget }
            for id in state.vitals.keys.sorted() {
                guard let other = state.entity(withID: id),
                      let oDef = catalog.unit(other.typeKey), !oDef.isBuilding,
                      manhattan(other.position, center) <= ab.radius,
                      var ov = state.vitals[id], ov.stasisTicks == 0,
                      canAffect(id, casterOwnerID: caster.ownerID, in: state, catalog: catalog) else { continue }
                ov.stormTicks = 240
                ov.stormDamage = ab.damage / 8
                state.vitals[id] = ov
            }

        case .hallucination:
            guard let tid = targetID,
                  let target = state.entity(withID: tid),
                  let tDef = catalog.unit(target.typeKey), !tDef.isBuilding else {
                return .invalidTarget
            }
            for _ in 0..<2 {
                let pos = freePosition(near: target.position, in: state)
                let hid = state.addEntity(typeKey: tDef.key,
                                          ownerID: caster.ownerID, position: pos)
                let cloned = EntityVitals(entityID: hid, hp: tDef.hp, maxHp: tDef.hp,
                                          shields: tDef.shields, energy: 0)
                state.vitals[hid] = cloned
                state.vitals[hid]?.isHallucination = true
                state.vitals[hid]?.hallucinationTicks = ab.durationTicks
                state.vitals[hid]?.lifespanTicks = ab.durationTicks
            }

        case .maelstrom:
            guard let center = effectPoint else { return .invalidTarget }
            for id in state.vitals.keys.sorted() {
                guard let other = state.entity(withID: id),
                      let oDef = catalog.unit(other.typeKey),
                      !oDef.isBuilding, !oDef.isMechanical,
                      manhattan(other.position, center) <= ab.radius,
                      var ov = state.vitals[id], ov.stasisTicks == 0,
                      canAffect(id, casterOwnerID: caster.ownerID, in: state, catalog: catalog) else { continue }
                ov.stunTicks = ab.durationTicks
                state.vitals[id] = ov
            }

        case .mindControl:
            guard let tid = targetID, tid != casterID,
                  let target = state.entity(withID: tid),
                  target.ownerID != caster.ownerID,
                  let tDef = catalog.unit(target.typeKey), !tDef.isBuilding,
                  var tv = state.vitals[tid] else { return .invalidTarget }
            if tDef.supply > 0 {
                var newEco = state.economies[caster.ownerID]
                    ?? PlayerEconomy(playerID: caster.ownerID)
                guard EconomySystem.canUseSupply(tDef.supply, in: newEco) else {
                    return .insufficientSupply
                }
                if var oldEco = state.economies[target.ownerID] {
                    _ = EconomySystem.releaseSupply(tDef.supply, in: &oldEco)
                    state.economies[target.ownerID] = oldEco
                }
                do { try EconomySystem.consumeSupply(tDef.supply, in: &newEco) }
                catch { return .insufficientSupply }
                state.economies[caster.ownerID] = newEco
            }
            state.setEntityOwner(tid, to: caster.ownerID)
            tv.hallucinationTicks = 0
            tv.isHallucination = false
            state.vitals[tid] = tv
            cv.shields = 0

        case .feedback:
            guard let tid = targetID,
                  let target = state.entity(withID: tid),
                  let tDef = catalog.unit(target.typeKey), !tDef.isBuilding,
                  var tv = state.vitals[tid], tv.energy > 0 else { return .invalidTarget }
            let drained = Int(tv.energy.rounded(.down))
            tv.energy = 0
            let result = DamageRules.apply(
                rawDamage: drained, type: .normal, targetSize: tDef.effectiveSize,
                armor: 0, shields: tv.shields, shieldArmor: 0,
                matrixShield: tv.matrixShield)
            applyDamage(result, to: &tv)
            state.vitals[tid] = tv

        case .recall:
            guard let center = effectPoint else { return .invalidTarget }
            let ids = state.vitals.keys.sorted().filter { id in
                guard let other = state.entity(withID: id),
                      let oDef = catalog.unit(other.typeKey),
                      other.ownerID == caster.ownerID, !oDef.isBuilding,
                      manhattan(other.position, center) <= ab.radius,
                      let ov = state.vitals[id],
                      ov.stasisTicks == 0, !ov.burrowed else { return false }
                return true
            }
            for id in ids {
                let pos = freePosition(near: caster.position, in: state)
                state.setEntityPosition(id, to: pos)
                state.movements.removeValue(forKey: id)
            }

        case .stasisField:
            guard let center = effectPoint else { return .invalidTarget }
            for id in state.vitals.keys.sorted() {
                guard let other = state.entity(withID: id),
                      let oDef = catalog.unit(other.typeKey), !oDef.isBuilding,
                      manhattan(other.position, center) <= ab.radius,
                      var ov = state.vitals[id], !ov.burrowed,
                      canAffect(id, casterOwnerID: caster.ownerID, in: state, catalog: catalog) else { continue }
                ov.stasisTicks = ab.durationTicks
                state.vitals[id] = ov
            }

        case .disruptionWeb:
            guard let center = effectPoint else { return .invalidTarget }
            for id in state.vitals.keys.sorted() {
                guard let other = state.entity(withID: id),
                      let oDef = catalog.unit(other.typeKey), !oDef.isFlying,
                      manhattan(other.position, center) <= ab.radius,
                      var ov = state.vitals[id],
                      canAffect(id, casterOwnerID: caster.ownerID, in: state, catalog: catalog) else { continue }
                ov.disruptionWebTicks = ab.durationTicks
                state.vitals[id] = ov
            }

        // MARK: - Zerg
        case .burrow:
            guard !cDef.isBuilding, !cDef.isFlying else { return .invalidTarget }
            cv.burrowed = !cv.burrowed
            if cv.burrowed { state.movements.removeValue(forKey: casterID) }

        case .consume:
            guard let tid = targetID, tid != casterID,
                  let target = state.entity(withID: tid),
                  target.ownerID == caster.ownerID,
                  let tDef = catalog.unit(target.typeKey), !tDef.isBuilding,
                  state.vitals[tid]?.stasisTicks == 0 else { return .invalidTarget }
            state.vitals[tid]?.isAlive = false
            CombatSystem.cleanupDeadEntities(in: &state, catalog: catalog)
            let cap = Double(cDef.energyMax > 0 ? cDef.energyMax : 200)
            cv.energy = min(cap, cv.energy + consumeEnergyGain)

        case .darkSwarm:
            guard let center = effectPoint else { return .invalidTarget }
            for id in state.vitals.keys.sorted() {
                guard let other = state.entity(withID: id),
                      let oDef = catalog.unit(other.typeKey), !oDef.isFlying,
                      manhattan(other.position, center) <= ab.radius,
                      var ov = state.vitals[id],
                      canAffect(id, casterOwnerID: caster.ownerID, in: state, catalog: catalog) else { continue }
                ov.darkSwarmTicks = ab.durationTicks
                state.vitals[id] = ov
            }

        case .ensnare:
            guard let center = effectPoint else { return .invalidTarget }
            for id in state.vitals.keys.sorted() where id != casterID {
                guard let other = state.entity(withID: id),
                      let oDef = catalog.unit(other.typeKey), !oDef.isBuilding,
                      manhattan(other.position, center) <= ab.radius,
                      var ov = state.vitals[id], ov.stasisTicks == 0,
                      canAffect(id, casterOwnerID: caster.ownerID, in: state, catalog: catalog) else { continue }
                ov.ensnareTicks = ab.durationTicks
                state.vitals[id] = ov
            }

        case .parasite:
            guard let tid = targetID,
                  let target = state.entity(withID: tid),
                  let tDef = catalog.unit(target.typeKey), !tDef.isBuilding,
                  var tv = state.vitals[tid] else { return .invalidTarget }
            tv.parasiteTicks = 999999
            state.vitals[tid] = tv

        case .plague:
            guard let center = effectPoint else { return .invalidTarget }
            for id in state.vitals.keys.sorted() where id != casterID {
                guard let other = state.entity(withID: id),
                      manhattan(other.position, center) <= ab.radius,
                      var ov = state.vitals[id], ov.stasisTicks == 0,
                      !ov.burrowed,
                      canAffect(id, casterOwnerID: caster.ownerID, in: state, catalog: catalog) else { continue }
                ov.plagueTicks = ab.durationTicks
                ov.plagueDamage = ab.damage
                state.vitals[id] = ov
            }

        case .spawnBroodling:
            guard let tid = targetID,
                  let target = state.entity(withID: tid),
                  target.ownerID != caster.ownerID,
                  let tDef = catalog.unit(target.typeKey),
                  !tDef.isBuilding, !tDef.isMechanical, !tDef.isFlying,
                  var tv = state.vitals[tid] else { return .invalidTarget }
            tv.hp = 0
            tv.isAlive = false
            state.vitals[tid] = tv
            CombatSystem.cleanupDeadEntities(in: &state, catalog: catalog)
            for _ in 0..<2 {
                let pos = freePosition(near: target.position, in: state)
                let bid = state.addEntity(typeKey: "zerg_broodling",
                                          ownerID: caster.ownerID, position: pos)
                state.vitals[bid] = EntityVitals(entityID: bid, hp: 30, maxHp: 30)
                state.vitals[bid]?.lifespanTicks = 3600
            }
        }

        cv.energy = max(0, cv.energy - Double(ab.energy))
        cv.abilityCooldown = ab.cooldownTicks
        state.vitals[casterID] = cv
        CombatSystem.cleanupDeadEntities(in: &state, catalog: catalog)
        return .cast
    }

    /// 每 tick 推进能量回复、状态计时与持续伤害（按 ID 升序，确定性）。
    public static func advanceOneTick(in state: inout GameState, catalog: ContentCatalog) {
        let ids = state.vitals.keys.sorted()
        for id in ids {
            guard var v = state.vitals[id], v.isAlive else { continue }
            if let def = state.entity(withID: id).flatMap({ catalog.unit($0.typeKey) }),
               def.energyMax > 0 {
                v.energy = min(Double(def.energyMax), v.energy + energyRegenPerTick)
                if v.cloaked, !def.isPermanentCloak {
                    v.energy = max(0, v.energy - cloakEnergyDrainPerTick)
                    if v.energy < 1.0 { v.cloaked = false }
                }
            }
            if v.abilityCooldown > 0 { v.abilityCooldown -= 1 }
            if v.stimTicks > 0 { v.stimTicks -= 1 }
            if v.lockdownTicks > 0 { v.lockdownTicks -= 1 }
            if v.stunTicks > 0 { v.stunTicks -= 1 }
            if v.stasisTicks > 0 { v.stasisTicks -= 1 }
            if v.ensnareTicks > 0 { v.ensnareTicks -= 1 }
            if v.darkSwarmTicks > 0 { v.darkSwarmTicks -= 1 }
            if v.disruptionWebTicks > 0 { v.disruptionWebTicks -= 1 }
            if v.parasiteTicks > 0 && v.parasiteTicks < 999999 { v.parasiteTicks -= 1 }
            if v.matrixTicks > 0 {
                v.matrixTicks -= 1
                if v.matrixTicks <= 0 { v.matrixShield = 0 }
            }
            if v.irradiateTicks > 0 && v.irradiateDamage > 0 {
                // 近似：无视护甲与护盾，在 900 tick 内扣完 irradiateDamage。
                v.hp = max(0, v.hp - Double(v.irradiateDamage) / 900.0)
                v.irradiateTicks -= 1
                if v.hp <= 0 { v.isAlive = false }
            }
            if v.plagueTicks > 0 && v.plagueDamage > 0 {
                // 无视护甲与护盾，直接扣 HP；Plague 不会将目标降至 1 HP 以下。
                let perTick = Double(v.plagueDamage) / 1200.0
                v.hp = max(1.0, v.hp - perTick)
                v.plagueTicks -= 1
            }
            if v.stormTicks > 0 && v.stormDamage > 0 {
                // Psionic Storm：每 30 tick 造成一次伤害，无视护甲与体型，先扣护盾。
                if v.stormTicks % 30 == 0 {
                    let absorbed = min(v.shields, Double(v.stormDamage))
                    v.shields -= absorbed
                    v.hp -= Double(v.stormDamage) - absorbed
                    if v.hp <= 0 { v.hp = 0; v.isAlive = false }
                }
                v.stormTicks -= 1
            }
            if v.lifespanTicks > 0 {
                v.lifespanTicks -= 1
                if v.lifespanTicks <= 0 { v.isAlive = false }
            }
            if v.isHallucination {
                if v.hallucinationTicks > 0 { v.hallucinationTicks -= 1 }
                if v.hallucinationTicks <= 0 { v.isAlive = false }
            }
            state.vitals[id] = v
        }
        CombatSystem.cleanupDeadEntities(in: &state, catalog: catalog)
    }

    private static func applyDamage(_ result: AppliedDamage, to vitals: inout EntityVitals) {
        vitals.matrixShield = max(0, vitals.matrixShield - result.matrixAbsorbed)
        if vitals.matrixShield <= 0 { vitals.matrixTicks = 0 }
        vitals.shields = max(0, vitals.shields - result.shieldsAbsorbed)
        let after = vitals.hp - result.hpLost
        vitals.hp = max(0, after)
        if after <= 0 { vitals.isAlive = false }
    }

    private static func manhattan(_ a: GridPosition, _ b: GridPosition) -> Int {
        return abs(a.x - b.x) + abs(a.y - b.y)
    }

    /// AoE 技能能否影响目标：友方或已被探测的敌方（隐形/潜地需探测）。
    private static func canAffect(
        _ id: EntityID,
        casterOwnerID: PlayerID,
        in state: GameState,
        catalog: ContentCatalog
    ) -> Bool {
        guard let entity = state.entity(withID: id) else { return false }
        if entity.ownerID == casterOwnerID { return true }
        return VisibilitySystem.canTarget(observerOwnerID: casterOwnerID,
                                          targetID: id, in: state, catalog: catalog)
    }

    private static let freeOffsets: [(Int, Int)] = [
        (1, 0), (-1, 0), (0, 1), (0, -1),
        (1, 1), (-1, 1), (1, -1), (-1, -1),
        (2, 0), (-2, 0), (0, 2), (0, -2)
    ]

    private static func freePosition(near origin: GridPosition,
                                     in state: GameState) -> GridPosition {
        guard let map = state.map else { return origin }
        for (dx, dy) in freeOffsets {
            let p = GridPosition(x: origin.x + dx, y: origin.y + dy)
            guard map.isPassable(p),
                  !state.entities.contains(where: { $0.position == p }) else { continue }
            return p
        }
        return origin
    }
}

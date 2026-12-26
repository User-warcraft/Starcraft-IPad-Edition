import Foundation

public enum CombatResult: Error, Equatable, CustomStringConvertible {
    case issued
    case invalidAttacker
    case invalidTarget
    case sameOwner
    case noWeapon
    case lockedDown
    case targetHidden

    public var description: String {
        switch self {
        case .issued: return "攻击命令已下发"
        case .invalidAttacker: return "攻击者不存在或已死亡"
        case .invalidTarget: return "目标不存在或已死亡"
        case .sameOwner: return "不能攻击友方单位"
        case .noWeapon: return "该单位没有对应目标的武器"
        case .lockedDown: return "单位被锁定，无法攻击"
        case .targetHidden: return "目标处于隐形或潜地状态且未被探测"
        }
    }
}

/// 战斗系统：攻击命令、射程/冷却判定、伤害结算、溅射与死亡清理。
/// 纯逻辑、确定性；只被 Simulation.stepOneTick() 驱动。
public enum CombatSystem {
    @discardableResult
    public static func issueAttack(
        attackerID: EntityID,
        targetID: EntityID,
        in state: inout GameState,
        catalog: ContentCatalog
    ) -> CombatResult {
        guard let attacker = state.entity(withID: attackerID),
              let av = state.vitals[attackerID], av.isAlive else { return .invalidAttacker }
        guard let target = state.entity(withID: targetID),
              let tv = state.vitals[targetID], tv.isAlive else { return .invalidTarget }
        guard attacker.ownerID != target.ownerID else { return .sameOwner }
        guard let aDef = catalog.unit(attacker.typeKey),
              weapon(for: aDef, targetIsFlying: catalog.unit(target.typeKey)?.isFlying ?? false) != nil else {
            return .noWeapon
        }
        guard av.lockdownTicks == 0 else { return .lockedDown }
        guard VisibilitySystem.canTarget(observerOwnerID: attacker.ownerID,
                                         targetID: targetID, in: state, catalog: catalog) else {
            return .targetHidden
        }
        state.combatOrders[attackerID] = CombatOrder(entityID: attackerID, targetID: targetID)
        return .issued
    }

    public static func clearOrder(entityID: EntityID, in state: inout GameState) {
        state.combatOrders.removeValue(forKey: entityID)
    }

    /// 推进一个 tick：按攻击者 ID 升序处理攻击，再统一清理死亡实体。
    public static func advanceOneTick(in state: inout GameState, catalog: ContentCatalog) {
        let orderIDs = state.combatOrders.keys.sorted()
        for attackerID in orderIDs {
            guard let order = state.combatOrders[attackerID],
                  let attacker = state.entity(withID: attackerID),
                  let av = state.vitals[attackerID], av.isAlive,
                  let target = state.entity(withID: order.targetID),
                  let tv = state.vitals[order.targetID], tv.isAlive,
                  let aDef = catalog.unit(attacker.typeKey),
                  let tDef = catalog.unit(target.typeKey) else {
                state.combatOrders.removeValue(forKey: attackerID)
                continue
            }
            guard av.lockdownTicks == 0 else { continue }
            guard VisibilitySystem.canTarget(observerOwnerID: attacker.ownerID,
                                             targetID: order.targetID, in: state,
                                             catalog: catalog) else { continue }
            guard var avar = state.vitals[attackerID], avar.attackCooldown <= 0,
                  avar.stunTicks == 0, avar.stasisTicks == 0,
                  !avar.burrowed, !avar.isHallucination else { continue }
            if !aDef.isFlying && avar.disruptionWebTicks > 0 { continue }
            guard var weapon = weapon(for: aDef, targetIsFlying: tDef.isFlying) else {
                state.combatOrders.removeValue(forKey: attackerID)
                continue
            }
            var range = ContentBootstrap.effectiveRange(weapon, for: aDef,
                                                        ownerID: attacker.ownerID,
                                                        in: state, catalog: catalog)
            let rules = state.activeMapRules
            var elevationDamageFactor = 1.0
            if let map = state.map {
                let attackerElevation = rules.elevation(at: attacker.position, in: map)
                let targetElevation = rules.elevation(at: target.position, in: map)
                if attackerElevation > targetElevation {
                    // 高地远程射程加成；近战不能跨高度差攻击（地图规则可配置）。
                    if weapon.range <= 1 && rules.meleeElevationBlock { continue }
                    range += rules.highGroundRangeBonus
                    elevationDamageFactor += rules.highGroundDamageBonus
                }
            }
            let distance = manhattan(attacker.position, target.position)
            guard distance <= range else { continue }

            weapon = WeaponSpec(
                damage: ContentBootstrap.effectiveDamage(weapon, for: aDef,
                                                         ownerID: attacker.ownerID,
                                                         in: state, catalog: catalog),
                type: weapon.type, cooldownTicks: weapon.cooldownTicks,
                range: weapon.range, splashRadius: weapon.splashRadius,
                upgradeStep: weapon.upgradeStep
            )
            applyHit(weapon: weapon, attacker: attacker, target: target,
                     tDef: tDef, in: &state, catalog: catalog,
                     factor: 1.0, damageFactor: elevationDamageFactor)

            // 特殊伤害：溅射按距离衰减（中心 100%、距离 1 为 50%、距离 2 为 25%），
            // 并受 MapRules.splashFriendlyFire 控制是否波及友方。
            if weapon.splashRadius > 0 {
                let splashIDs = state.entities
                    .filter { other in
                        guard other.id != target.id,
                              state.vitals[other.id]?.isAlive == true else { return false }
                        if other.ownerID != attacker.ownerID {
                            return manhattan(other.position, target.position) <= weapon.splashRadius &&
                                   VisibilitySystem.canTarget(observerOwnerID: attacker.ownerID,
                                                              targetID: other.id, in: state,
                                                              catalog: catalog)
                        }
                        return rules.splashFriendlyFire &&
                               manhattan(other.position, target.position) <= weapon.splashRadius
                    }
                    .sorted { $0.id < $1.id }
                    .map { $0.id }
                for sid in splashIDs {
                    guard let other = state.entity(withID: sid),
                          let oDef = catalog.unit(other.typeKey) else { continue }
                    let d = manhattan(other.position, target.position)
                    let falloff = d <= 1 ? 0.5 : 0.25
                    applyHit(weapon: weapon, attacker: attacker, target: other,
                             tDef: oDef, in: &state, catalog: catalog,
                             factor: falloff, damageFactor: elevationDamageFactor)
                }
            }

            let baseCooldown = avar.stimTicks > 0
                ? max(1, weapon.cooldownTicks / 2)
                : weapon.cooldownTicks
            avar.attackCooldown = avar.ensnareTicks > 0
                ? Int((Double(baseCooldown) * 1.25).rounded(.up))
                : baseCooldown
            state.vitals[attackerID] = avar
        }
        cleanupDeadEntities(in: &state, catalog: catalog)
    }

    /// 每 tick 递减攻击冷却（在攻击判定之前调用）。
    public static func tickCooldowns(in state: inout GameState) {
        let ids = state.vitals.keys.sorted()
        for id in ids {
            guard var v = state.vitals[id] else { continue }
            if v.attackCooldown > 0 { v.attackCooldown -= 1 }
            state.vitals[id] = v
        }
    }

    private static func weapon(for def: UnitDefinition, targetIsFlying: Bool) -> WeaponSpec? {
        return targetIsFlying ? def.airWeapon : def.groundWeapon
    }

    private static func manhattan(_ a: GridPosition, _ b: GridPosition) -> Int {
        return abs(a.x - b.x) + abs(a.y - b.y)
    }

    private static func applyHit(
        weapon: WeaponSpec,
        attacker: Entity,
        target: Entity,
        tDef: UnitDefinition,
        in state: inout GameState,
        catalog: ContentCatalog,
        factor: Double,
        damageFactor: Double = 1.0
    ) {
        guard var tv = state.vitals[target.id], tv.isAlive, tv.stasisTicks == 0 else { return }
        // 隐形 / Burrow：仅当攻击方能够探测到目标时才能命中（统一由 VisibilitySystem 判定）。
        guard VisibilitySystem.canTarget(observerOwnerID: attacker.ownerID,
                                         targetID: target.id, in: state, catalog: catalog) else {
            return
        }
        // Dark Swarm：范围内的地面单位免疫远程攻击（range > 1）。
        if tv.darkSwarmTicks > 0, weapon.range > 1 { return }
        let targetArmor = ContentBootstrap.effectiveArmor(for: tDef, ownerID: target.ownerID,
                                                          in: state, catalog: catalog)
        let shieldArmor = ContentBootstrap.shieldArmorLevel(ownerID: target.ownerID,
                                                            in: state, catalog: catalog)
        let effectiveFactor = factor * (tv.isHallucination ? 2.0 : 1.0)
        let raw = max(1, Int((Double(weapon.damage) * effectiveFactor).rounded(.down)))
        let result = DamageRules.apply(
            rawDamage: raw, type: weapon.type,
            targetSize: tDef.effectiveSize,
            armor: targetArmor, shields: tv.shields,
            shieldArmor: shieldArmor, matrixShield: tv.matrixShield,
            damageFactor: damageFactor
        )
        tv.matrixShield = max(0, tv.matrixShield - result.matrixAbsorbed)
        if tv.matrixShield <= 0 { tv.matrixTicks = 0 }
        tv.shields = max(0, tv.shields - result.shieldsAbsorbed)
        let hpAfter = tv.hp - result.hpLost
        tv.hp = max(0, hpAfter)
        if hpAfter <= 0.0 {
            tv.hp = 0
            tv.isAlive = false
        }
        state.vitals[target.id] = tv
    }

    /// 死亡清理：释放人口、移除实体与所有关联状态、解除指向它的命令。
    public static func cleanupDeadEntities(in state: inout GameState, catalog: ContentCatalog) {
        let dead = state.vitals.values.filter { !$0.isAlive }.map { $0.entityID }.sorted()
        guard !dead.isEmpty else { return }
        for id in dead {
            if let entity = state.entity(withID: id),
               let def = catalog.unit(entity.typeKey), def.supply > 0,
               var eco = state.economies[entity.ownerID] {
                EconomySystem.releaseSupply(def.supply, in: &eco)
                state.economies[entity.ownerID] = eco
            }
            // 运输机阵亡时释放所载乘客（Phase 4）。
            TransportSystem.releaseCargo(of: id, in: &state, catalog: catalog)
            state.removeEntity(id)
        }
        let remainingTargets = Set(state.vitals.keys)
        let staleOrders = state.combatOrders.values
            .filter { !remainingTargets.contains($0.targetID) }
            .map { $0.entityID }
        for id in staleOrders {
            state.combatOrders.removeValue(forKey: id)
        }
    }
}

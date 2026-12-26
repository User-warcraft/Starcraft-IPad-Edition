import Foundation

/// 伤害结算结果（按 DeterministicFingerprint 要求，所有数值确定）。
public struct AppliedDamage: Equatable, Sendable {
    public let matrixAbsorbed: Double
    public let shieldsAbsorbed: Double
    public let hpLost: Double
    public let total: Double

    public init(matrixAbsorbed: Double = 0, shieldsAbsorbed: Double = 0,
                hpLost: Double = 0, total: Double = 0) {
        self.matrixAbsorbed = matrixAbsorbed
        self.shieldsAbsorbed = shieldsAbsorbed
        self.hpLost = hpLost
        self.total = total
    }
}

/// 伤害结算规则（来源：GAME_COMPATIBILITY.md 4.2，多源核实）。
///
/// 顺序：
/// 1. Defensive Matrix 先吸收（无护甲、全类型 100%）。
/// 2. 若有护盾：按护盾护甲减免、护盾始终承受 100% 伤害，无视体型倍率。
/// 3. 剩余伤害打到 HP：先减单位基础护甲，再乘体型倍率（Explosive/Concussive）。
/// 4. 单次伤害 ≤ 0.5 时按 0.5 计（半点伤害规则）。
public enum DamageRules {
    public static let minimumDamage: Double = 0.5

    /// 计算一次普通武器攻击对目标的最终伤害分配。
    /// - parameters:
    ///   - rawDamage: 武器原始伤害（含武器升级加成）
    ///   - type: 伤害类型
    ///   - targetSize: 目标体型（建筑视为 Large）
    ///   - armor: 目标基础护甲
    ///   - shields: 目标当前护盾
    ///   - shieldArmor: 护盾护甲减免（Protoss Shield Armor 升级）
    ///   - matrixShield: 目标当前 Defensive Matrix 护盾
    public static func apply(
        rawDamage: Int,
        type: DamageType,
        targetSize: UnitSize,
        armor: Int,
        shields: Double,
        shieldArmor: Int = 0,
        matrixShield: Double = 0,
        damageFactor: Double = 1.0
    ) -> AppliedDamage {
        guard rawDamage > 0, damageFactor.isFinite, damageFactor > 0 else { return AppliedDamage() }
        var remaining = Double(rawDamage) * damageFactor
        var matrixAbsorbed = 0.0
        var shieldsAbsorbed = 0.0
        var hpLost = 0.0

        if matrixShield > 0 {
            matrixAbsorbed = min(remaining, matrixShield)
            remaining -= matrixAbsorbed
            if remaining <= 0 {
                return AppliedDamage(matrixAbsorbed: matrixAbsorbed, total: matrixAbsorbed)
            }
        }

        if shields > 0 {
            let shieldDamage = max(minimumDamage, remaining - Double(max(0, shieldArmor)))
            shieldsAbsorbed = min(shieldDamage, shields)
            remaining = max(0, shieldDamage - shieldsAbsorbed)
            if remaining <= 0 {
                return AppliedDamage(matrixAbsorbed: matrixAbsorbed,
                                     shieldsAbsorbed: shieldsAbsorbed,
                                     total: matrixAbsorbed + shieldsAbsorbed)
            }
        }

        // 半点伤害规则：单次命中不低于 0.5。
        let afterArmor = remaining - Double(max(0, armor))
        let multiplier = type.multiplier(vs: targetSize)
        let hpDamage = max(minimumDamage, afterArmor * multiplier)
        hpLost = hpDamage
        return AppliedDamage(
            matrixAbsorbed: matrixAbsorbed,
            shieldsAbsorbed: shieldsAbsorbed,
            hpLost: hpLost,
            total: matrixAbsorbed + shieldsAbsorbed + hpLost
        )
    }

    /// 技能伤害：绝大多数技能无视护甲与体型，直接扣 HP；Yamato 是 Explosive 武器伤害。
    public static func applySpell(
        damage: Int,
        ignoresArmor: Bool = true,
        ignoresShields: Bool = false,
        targetSize: UnitSize = .large,
        armor: Int = 0,
        shields: Double = 0,
        matrixShield: Double = 0
    ) -> AppliedDamage {
        guard damage > 0 else { return AppliedDamage() }
        var remaining = Double(damage)
        var matrixAbsorbed = 0.0
        var shieldsAbsorbed = 0.0
        var hpLost = 0.0

        if matrixShield > 0 {
            matrixAbsorbed = min(remaining, matrixShield)
            remaining -= matrixAbsorbed
            if remaining <= 0 {
                return AppliedDamage(matrixAbsorbed: matrixAbsorbed, total: matrixAbsorbed)
            }
        }
        if !ignoresShields, shields > 0 {
            shieldsAbsorbed = min(remaining, shields)
            remaining -= shieldsAbsorbed
            if remaining <= 0 {
                return AppliedDamage(matrixAbsorbed: matrixAbsorbed,
                                     shieldsAbsorbed: shieldsAbsorbed,
                                     total: matrixAbsorbed + shieldsAbsorbed)
            }
        }
        let effective = ignoresArmor ? remaining : max(minimumDamage, remaining - Double(max(0, armor)))
        hpLost = effective
        return AppliedDamage(matrixAbsorbed: matrixAbsorbed,
                             shieldsAbsorbed: shieldsAbsorbed,
                             hpLost: hpLost,
                             total: matrixAbsorbed + shieldsAbsorbed + hpLost)
    }
}

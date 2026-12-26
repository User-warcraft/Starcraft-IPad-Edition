// 验证探针用最小纯逻辑模块：已核实的 Brood War 伤害机制。
// 目的：证明平台无关逻辑可在 Windows 用 Swift 编译并单测，不代表游戏引擎实现。

public enum DamageType: String, Sendable {
    case normal, explosive, concussive
}

public enum UnitSize: String, Sendable {
    case small, medium, large
}

/// 伤害类型 × 目标体型倍率（GAME_COMPATIBILITY.md 4.2 已核实）
public func sizeMultiplier(_ type: DamageType, _ size: UnitSize) -> Int {
    switch (type, size) {
    case (.normal, _):                    return 100
    case (.explosive, .small):            return 50
    case (.explosive, .medium):           return 75
    case (.explosive, .large):            return 100
    case (.concussive, .small):           return 100
    case (.concussive, .medium):          return 50
    case (.concussive, .large):           return 25
    }
}

/// 确定性伤害计算：先减护甲，再乘体型倍率，下限 0.5。
public func damage(base: Int, armor: Int, type: DamageType, size: UnitSize) -> Double {
    let afterArmor = Double(max(base - armor, 0))
    let result = afterArmor * Double(sizeMultiplier(type, size)) / 100.0
    return max(result, 0.5)
}

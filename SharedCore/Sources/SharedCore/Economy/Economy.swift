import Foundation

/// 资源数量。矿物与气体分开，值语义。
public struct Resources: Codable, Equatable, Sendable {
    public let minerals: Int
    public let gas: Int

    public init(minerals: Int, gas: Int) {
        self.minerals = minerals
        self.gas = gas
    }

    public static let zero = Resources(minerals: 0, gas: 0)

    /// 是否足以支付给定成本（逐项比较，不允许负债）。
    public func covers(_ cost: Resources) -> Bool {
        return minerals >= cost.minerals && gas >= cost.gas
    }
}

/// 玩家经济状态：资源储量 + 人口使用量/上限。
/// 所有字段 internal(set)，只能通过 EconomySystem 的正式接口修改。
public struct PlayerEconomy: Codable, Equatable, Sendable {
    /// 所属玩家 ID。作为确定性序列化的稳定键载体。
    public let playerID: PlayerID
    public internal(set) var resources: Resources
    public internal(set) var supplyUsed: Int
    public internal(set) var supplyCap: Int

    public init(playerID: PlayerID = 0, resources: Resources = .zero,
                supplyUsed: Int = 0, supplyCap: Int = 0) {
        self.playerID = playerID
        self.resources = resources
        self.supplyUsed = supplyUsed
        self.supplyCap = supplyCap
    }
}

/// 经济操作结果。明确区分拒绝原因，便于上层报告与测试。
public enum EconomyActionResult: Error, Equatable, CustomStringConvertible {
    case insufficientResources(need: Resources, have: Resources)
    case insufficientSupply(need: Int, cap: Int, used: Int)
    case negativeAmount(String)

    public var description: String {
        switch self {
        case .insufficientResources(let need, let have):
            return "资源不足: 需要 \(need.minerals) 矿/\(need.gas) 气，拥有 \(have.minerals)/\(have.gas)"
        case .insufficientSupply(let need, let cap, let used):
            return "人口不足: 需要 \(need)，上限 \(cap)，已用 \(used)"
        case .negativeAmount(let field):
            return "数量不能为负: \(field)"
        }
    }
}

/// 经济系统：所有资源/人口修改的正式入口。
/// 纯逻辑、确定性；不缓存、不依赖外部状态。Phase 2 不含采矿工人行为。
public enum EconomySystem {
    /// 增加资源（正数校验）。
    @discardableResult
    public static func add(_ amount: Resources, to economy: inout PlayerEconomy) -> Bool {
        guard amount.minerals >= 0, amount.gas >= 0 else { return false }
        economy.resources = Resources(
            minerals: economy.resources.minerals + amount.minerals,
            gas: economy.resources.gas + amount.gas
        )
        return true
    }

    /// 扣除资源；不足则拒绝且不修改任何字段（原子性）。
    @discardableResult
    public static func spend(_ cost: Resources, from economy: inout PlayerEconomy) throws -> Bool {
        guard cost.minerals >= 0, cost.gas >= 0 else {
            throw EconomyActionResult.negativeAmount("cost")
        }
        guard economy.resources.covers(cost) else {
            throw EconomyActionResult.insufficientResources(
                need: cost, have: economy.resources)
        }
        economy.resources = Resources(
            minerals: economy.resources.minerals - cost.minerals,
            gas: economy.resources.gas - cost.gas
        )
        return true
    }

    /// 检查人口是否允许再增加 n 个单位。
    public static func canUseSupply(_ n: Int, in economy: PlayerEconomy) -> Bool {
        guard n >= 0 else { return false }
        return economy.supplyUsed + n <= economy.supplyCap
    }

    /// 占用人口；超出上限则拒绝且不修改。
    @discardableResult
    public static func consumeSupply(_ n: Int, in economy: inout PlayerEconomy) throws -> Bool {
        guard n >= 0 else { throw EconomyActionResult.negativeAmount("supply") }
        guard canUseSupply(n, in: economy) else {
            throw EconomyActionResult.insufficientSupply(
                need: n, cap: economy.supplyCap, used: economy.supplyUsed)
        }
        economy.supplyUsed += n
        return true
    }

    /// 释放人口（正数校验）。
    @discardableResult
    public static func releaseSupply(_ n: Int, in economy: inout PlayerEconomy) -> Bool {
        guard n >= 0 else { return false }
        economy.supplyUsed = max(0, economy.supplyUsed - n)
        return true
    }

    /// 设置人口上限（如建造补给站）。不允许低于当前已用人口。
    @discardableResult
    public static func setSupplyCap(_ cap: Int, in economy: inout PlayerEconomy) -> Bool {
        guard cap >= 0, cap >= economy.supplyUsed else { return false }
        economy.supplyCap = cap
        return true
    }
}

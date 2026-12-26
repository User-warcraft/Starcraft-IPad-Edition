import Foundation

// MARK: - Phase 4 模拟状态数据结构
// 值类型且自带稳定 ID；GameState 以有序数组编码，保证字节级确定性。

/// 被装载的乘客（保存 typeKey 以便卸载/迫降时还原实体）。
public struct TransportPassenger: Codable, Equatable, Sendable {
    public let entityID: EntityID
    public let typeKey: String

    public init(entityID: EntityID, typeKey: String) {
        self.entityID = entityID
        self.typeKey = typeKey
    }
}

/// 运输工具装载状态。乘客按 entityID 升序保存；乘客实体在装载期间从 world 中移除，
/// 但保留 vitals（仍存活），因此运输机死亡时可以释放或阵亡乘客。
public struct TransportState: Codable, Equatable, Sendable {
    public let transportID: EntityID
    public var passengers: [TransportPassenger]
    public var cargoUsed: Int
    /// 若已下发"移动到指定点后空投"，记录空投目标；到达后自动卸载。
    public var unloadTarget: GridPosition?

    public init(transportID: EntityID, passengers: [TransportPassenger] = [],
                cargoUsed: Int = 0, unloadTarget: GridPosition? = nil) {
        self.transportID = transportID
        self.passengers = passengers.sorted { $0.entityID < $1.entityID }
        self.cargoUsed = cargoUsed
        self.unloadTarget = unloadTarget
    }

    public mutating func add(_ passenger: TransportPassenger, slots: Int) {
        passengers.append(passenger)
        passengers.sort { $0.entityID < $1.entityID }
        cargoUsed += slots
    }

    public mutating func removeAll() {
        passengers.removeAll()
        cargoUsed = 0
        unloadTarget = nil
    }
}

public enum TransportResult: Error, Equatable, CustomStringConvertible {
    case issued
    case invalidTransport
    case notTransport
    case invalidPassenger
    case notSameOwner
    case outOfRange
    case noCargoSpace
    case alreadyLoaded
    case empty
    case invalidDropPoint
    case noPath

    public var description: String {
        switch self {
        case .issued: return "运输指令已下发"
        case .invalidTransport: return "运输单位不存在或已死亡"
        case .notTransport: return "该单位不具备运输能力"
        case .invalidPassenger: return "乘客不存在、不可装载或已阵亡"
        case .notSameOwner: return "不能装载其它玩家的单位"
        case .outOfRange: return "乘客不在装载范围内"
        case .noCargoSpace: return "运输空间不足"
        case .alreadyLoaded: return "该单位已在运输中"
        case .empty: return "运输工具为空"
        case .invalidDropPoint: return "空投落点不可通行"
        case .noPath: return "无法到达空投点"
        }
    }
}

/// 采集循环事件（资源耗尽与自动改采）。
public enum MiningEvent: Equatable, Sendable {
    case nodeDepleted(nodeID: UInt64)
    case workerRetargeted(workerID: EntityID, nodeID: UInt64)
}

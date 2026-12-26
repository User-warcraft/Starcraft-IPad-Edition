import Foundation
import SharedCore

/// 选择集与编队。仅保存实体 ID，不缓存实体属性，始终从 GameState 实时读取。
public struct SelectionState: Codable, Equatable, Sendable {
    public var entityIDs: [EntityID]
    /// 编队槽位（1...9），按 slot 升序保存以保证确定性编码。
    public var controlGroups: [ControlGroup]

    public struct ControlGroup: Codable, Equatable, Sendable {
        public let slot: Int
        public var entityIDs: [EntityID]

        public init(slot: Int, entityIDs: [EntityID]) {
            self.slot = slot
            self.entityIDs = SelectionState.uniqueSorted(entityIDs)
        }
    }

    public init(entityIDs: [EntityID] = [], controlGroups: [ControlGroup] = []) {
        self.entityIDs = SelectionState.uniqueSorted(entityIDs)
        self.controlGroups = controlGroups.sorted { $0.slot < $1.slot }
    }

    public static func uniqueSorted(_ ids: [EntityID]) -> [EntityID] {
        var seen = Set<EntityID>()
        var out: [EntityID] = []
        for id in ids where seen.insert(id).inserted { out.append(id) }
        return out.sorted()
    }

    public var isEmpty: Bool { entityIDs.isEmpty }

    public mutating func replace(with ids: [EntityID]) {
        entityIDs = Self.uniqueSorted(ids)
    }

    public mutating func add(_ ids: [EntityID]) {
        entityIDs = Self.uniqueSorted(entityIDs + ids)
    }

    public mutating func toggle(_ id: EntityID) {
        if entityIDs.contains(id) {
            entityIDs.removeAll { $0 == id }
        } else {
            entityIDs = Self.uniqueSorted(entityIDs + [id])
        }
    }

    public mutating func clear() {
        entityIDs = []
    }

    /// 移除已死亡实体，可选限定为单一玩家（只保留己方可选单位）。
    public mutating func prune(in state: GameState, ownerID: PlayerID? = nil) {
        let alive = Set(state.entities.filter { e in
            ownerID == nil || e.ownerID == ownerID
        }.map { $0.id })
        entityIDs.removeAll { !alive.contains($0) }
        for i in controlGroups.indices {
            controlGroups[i].entityIDs.removeAll { !alive.contains($0) }
        }
        controlGroups.removeAll { $0.entityIDs.isEmpty }
    }

    public mutating func assignControlGroup(slot: Int, simulation: Simulation,
                                            ownerID: PlayerID) {
        guard (1...9).contains(slot) else { return }
        let valid = entityIDs.filter { id in
            guard let e = simulation.state.entity(withID: id) else { return false }
            return e.ownerID == ownerID
        }
        let group = ControlGroup(slot: slot, entityIDs: valid)
        if let idx = controlGroups.firstIndex(where: { $0.slot == slot }) {
            if valid.isEmpty { controlGroups.remove(at: idx) }
            else { controlGroups[idx] = group }
        } else if !valid.isEmpty {
            controlGroups.append(group)
            controlGroups.sort { $0.slot < $1.slot }
        }
    }

    @discardableResult
    public mutating func recallControlGroup(slot: Int, simulation: Simulation,
                                            ownerID: PlayerID) -> Bool {
        guard let group = controlGroups.first(where: { $0.slot == slot }) else { return false }
        let valid = group.entityIDs.filter { id in
            guard let e = simulation.state.entity(withID: id) else { return false }
            return e.ownerID == ownerID
        }
        guard !valid.isEmpty else { return false }
        entityIDs = Self.uniqueSorted(valid)
        // 编队双击镜头定位：返回首个实体位置由调用方居中。
        return true
    }

    public func group(at slot: Int) -> ControlGroup? {
        controlGroups.first { $0.slot == slot }
    }
}

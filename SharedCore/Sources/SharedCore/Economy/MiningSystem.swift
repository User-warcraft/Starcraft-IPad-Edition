import Foundation

public enum MiningResult: Error, Equatable, CustomStringConvertible {
    case issued
    case invalidWorker
    case invalidNode
    case nodeExhausted
    case noDropoff
    case moveFailed

    public var description: String {
        switch self {
        case .issued: return "采集命令已下发"
        case .invalidWorker: return "不是有效工人单位"
        case .invalidNode: return "资源节点不存在"
        case .nodeExhausted: return "资源节点已耗尽"
        case .noDropoff: return "没有可用的交货建筑"
        case .moveFailed: return "无法规划前往资源点的路径"
        }
    }
}

/// 资源采集系统：工人往返于资源节点与交货建筑之间，按 tick 推进。
/// 每趟携带 8 单位资源（与原版一致）；采集/交货耗时为 Phase 3 节奏近似值。
/// Phase 4 新增资源耗尽事件与工人自动改采邻近剩余矿点。
public enum MiningSystem {
    public static let cargoPerTrip = 8
    public static let harvestTicks = 30
    public static let dropoffTicks = 10

    @discardableResult
    public static func issueGather(
        workerID: EntityID,
        nodeID: UInt64,
        in state: inout GameState,
        catalog: ContentCatalog,
        occupancies: [EntityPlacement] = []
    ) -> MiningResult {
        guard let worker = state.entity(withID: workerID),
              let def = catalog.unit(worker.typeKey), def.isWorker,
              state.vitals[workerID]?.isAlive == true else { return .invalidWorker }
        guard let node = state.resourceNode(withID: nodeID) else { return .invalidNode }
        guard node.remaining > 0 else { return .nodeExhausted }
        guard dropoff(for: worker.ownerID, kind: node.kind, in: state, catalog: catalog) != nil else {
            return .noDropoff
        }

        state.workerStates[workerID] = WorkerState(
            entityID: workerID, phase: .movingToResource, nodeID: nodeID)
        let move = MovementSystem.issueMove(
            entityID: workerID, from: worker.position, to: node.position,
            speed: ContentBootstrap.effectiveSpeed(for: def, ownerID: worker.ownerID, in: state, catalog),
            in: &state, occupancies: occupancies, isFlying: def.isFlying)
        guard move.isSuccess else {
            state.workerStates[workerID] = WorkerState(entityID: workerID, phase: .idle)
            return .moveFailed
        }
        return .issued
    }

    /// 每 tick 推进所有工人采集循环。应在 MovementSystem.advanceOneTick 之后调用。
    @discardableResult
    public static func advanceOneTick(
        in state: inout GameState,
        catalog: ContentCatalog,
        occupancies: [EntityPlacement] = []
    ) -> [MiningEvent] {
        var events: [MiningEvent] = []
        let ids = state.workerStates.keys.sorted()
        for id in ids {
            guard var ws = state.workerStates[id],
                  ws.phase != .idle,
                  let worker = state.entity(withID: id),
                  let def = catalog.unit(worker.typeKey),
                  let vitals = state.vitals[id], vitals.isAlive else { continue }
            guard vitals.lockdownTicks == 0, vitals.stunTicks == 0,
                  vitals.stasisTicks == 0, !vitals.burrowed else { continue }

            switch ws.phase {
            case .idle:
                continue

            case .movingToResource:
                guard let nodeID = ws.nodeID,
                      let node = state.resourceNode(withID: nodeID), node.remaining > 0 else {
                    if let nodeID = ws.nodeID,
                       state.resourceNode(withID: nodeID)?.remaining == 0 {
                        events.append(.nodeDepleted(nodeID: nodeID))
                    }
                    if retarget(id, kind: ws.nodeID.flatMap({
                        state.resourceNode(withID: $0)?.kind
                    }) ?? .mineral, in: &state, catalog: catalog,
                               occupancies: occupancies) {
                        ws = state.workerStates[id] ?? ws
                        events.append(.workerRetargeted(
                            workerID: id, nodeID: ws.nodeID ?? 0))
                    } else {
                        ws.phase = .idle
                        state.workerStates[id] = ws
                        MovementSystem.clear(entityID: id, in: &state)
                    }
                    continue
                }
                if hasArrived(id, at: node.position, in: state) {
                    ws.phase = .harvesting
                    ws.ticksLeft = harvestTicks
                    state.workerStates[id] = ws
                    MovementSystem.clear(entityID: id, in: &state)
                }

            case .harvesting:
                guard let nodeID = ws.nodeID,
                      var node = state.resourceNode(withID: nodeID), node.remaining > 0 else {
                    if let nodeID = ws.nodeID,
                       state.resourceNode(withID: nodeID)?.remaining == 0 {
                        events.append(.nodeDepleted(nodeID: nodeID))
                    }
                    if retarget(id, kind: ws.nodeID.flatMap({
                        state.resourceNode(withID: $0)?.kind
                    }) ?? .mineral, in: &state, catalog: catalog,
                               occupancies: occupancies) {
                        ws = state.workerStates[id] ?? ws
                        events.append(.workerRetargeted(
                            workerID: id, nodeID: ws.nodeID ?? 0))
                    } else {
                        ws.phase = .idle
                        state.workerStates[id] = ws
                    }
                    continue
                }
                ws.ticksLeft -= 1
                if ws.ticksLeft <= 0 {
                    let amount = min(cargoPerTrip, node.remaining)
                    node.remaining -= amount
                    if let idx = state.resourceNodes.firstIndex(where: { $0.id == nodeID }) {
                        state.resourceNodes[idx] = node
                    }
                    if node.kind == .mineral { ws.cargoMinerals = amount }
                    else { ws.cargoGas = amount }
                    if node.remaining == 0 { events.append(.nodeDepleted(nodeID: nodeID)) }
                    guard let dropoffPoint = dropoffPoint(
                        for: worker.ownerID, kind: node.kind,
                        near: worker.position, in: state, catalog: catalog) else {
                        ws.phase = .idle
                        state.workerStates[id] = ws
                        continue
                    }
                    ws.phase = .returning
                    ws.ticksLeft = dropoffTicks
                    state.workerStates[id] = ws
                    _ = MovementSystem.issueMove(
                        entityID: id, from: worker.position, to: dropoffPoint,
                        speed: ContentBootstrap.effectiveSpeed(for: def, ownerID: worker.ownerID, in: state, catalog),
                        in: &state, occupancies: occupancies, isFlying: def.isFlying)
                } else {
                    state.workerStates[id] = ws
                }

            case .returning:
                let kind = ws.nodeID.flatMap({
                    state.resourceNode(withID: $0)?.kind
                }) ?? .mineral
                let points = dropoffPoints(
                    for: worker.ownerID, kind: kind, in: state, catalog: catalog)
                guard !points.isEmpty else {
                    ws.phase = .idle
                    state.workerStates[id] = ws
                    continue
                }
                if hasArrived(id, atAny: points, in: state) {
                    ws.ticksLeft -= 1
                    if ws.ticksLeft <= 0 {
                        let cargo = Resources(minerals: ws.cargoMinerals, gas: ws.cargoGas)
                        var eco = state.economies[worker.ownerID]
                            ?? PlayerEconomy(playerID: worker.ownerID)
                        _ = EconomySystem.add(cargo, to: &eco)
                        state.economies[worker.ownerID] = eco
                        ws.cargoMinerals = 0
                        ws.cargoGas = 0
                        ws.ticksLeft = 0
                        let oldNodeID = ws.nodeID
                        if let nodeID = oldNodeID,
                           let node = state.resourceNode(withID: nodeID), node.remaining > 0 {
                            ws.phase = .movingToResource
                            state.workerStates[id] = ws
                            _ = MovementSystem.issueMove(
                                entityID: id, from: worker.position, to: node.position,
                                speed: ContentBootstrap.effectiveSpeed(for: def, ownerID: worker.ownerID, in: state, catalog),
                                in: &state, occupancies: occupancies, isFlying: def.isFlying)
                        } else if let nodeID = oldNodeID,
                                  state.resourceNode(withID: nodeID)?.remaining == 0,
                                  retarget(id, kind: kind, in: &state, catalog: catalog,
                                           occupancies: occupancies) {
                            ws = state.workerStates[id] ?? ws
                            events.append(.workerRetargeted(
                                workerID: id, nodeID: ws.nodeID ?? 0))
                        } else {
                            ws.phase = .idle
                            state.workerStates[id] = ws
                        }
                    } else {
                        state.workerStates[id] = ws
                    }
                } else {
                    state.workerStates[id] = ws
                }
            }
        }
        return events
    }

    public static func stop(workerID: EntityID, in state: inout GameState) {
        state.workerStates[workerID] = WorkerState(entityID: workerID, phase: .idle)
        MovementSystem.clear(entityID: workerID, in: &state)
    }

    /// 资源耗尽后自动改采最近的同类型剩余节点（按距离、nodeID 字典序确定）。
    private static func retarget(
        _ workerID: EntityID,
        kind: ResourceKind,
        in state: inout GameState,
        catalog: ContentCatalog,
        occupancies: [EntityPlacement]
    ) -> Bool {
        guard let worker = state.entity(withID: workerID),
              let def = catalog.unit(worker.typeKey), def.isWorker,
              let next = nearestNode(kind: kind, near: worker.position,
                                     ownerID: worker.ownerID,
                                     in: state, catalog: catalog) else { return false }
        let result = issueGather(workerID: workerID, nodeID: next.id,
                                 in: &state, catalog: catalog, occupancies: occupancies)
        return result == .issued
    }

    private static func nearestNode(
        kind: ResourceKind,
        near origin: GridPosition,
        ownerID: PlayerID,
        in state: GameState,
        catalog: ContentCatalog
    ) -> ResourceNode? {
        let candidates = state.resourceNodes
            .filter { $0.kind == kind && $0.remaining > 0 }
            .sorted { a, b in
                let da = abs(a.position.x - origin.x) + abs(a.position.y - origin.y)
                let db = abs(b.position.x - origin.x) + abs(b.position.y - origin.y)
                if da != db { return da < db }
                return a.id < b.id
            }
        guard let first = candidates.first else { return nil }
        // 确认该节点存在可用交货点，避免把工人派到无法交货的矿点。
        guard dropoff(for: ownerID, kind: kind, in: state, catalog: catalog) != nil else {
            return nil
        }
        return first
    }

    private static func hasArrived(_ id: EntityID, at position: GridPosition,
                                   in state: GameState) -> Bool {
        guard let entity = state.entity(withID: id) else { return false }
        if entity.position == position { return true }
        if let mv = state.movements[id], mv.status == .arrived, mv.target == position { return true }
        return false
    }

    private static func hasArrived(_ id: EntityID, atAny positions: [GridPosition],
                                   in state: GameState) -> Bool {
        guard let entity = state.entity(withID: id) else { return false }
        if positions.contains(entity.position) { return true }
        if let mv = state.movements[id], mv.status == .arrived,
           positions.contains(mv.target) { return true }
        return false
    }

    /// 交货落点集合：目标建筑占格外一圈的可通行格，排除所有建筑占格。
    private static func dropoffPoints(
        for ownerID: PlayerID,
        kind: ResourceKind,
        in state: GameState,
        catalog: ContentCatalog
    ) -> [GridPosition] {
        guard let dropoff = dropoff(for: ownerID, kind: kind, in: state, catalog: catalog),
              let map = state.map,
              let def = catalog.unit(dropoff.typeKey) else { return [] }
        let target = EntityPlacement(entityID: dropoff.id, origin: dropoff.position,
                                     footprint: def.footprint)
        let occupied = Set(target.occupiedCells)
        let buildings = state.entities.compactMap { e -> EntityPlacement? in
            guard let d = catalog.unit(e.typeKey), d.isBuilding else { return nil }
            return EntityPlacement(entityID: e.id, origin: e.position, footprint: d.footprint)
        }
        var result: [GridPosition] = []
        var seen = Set<GridPosition>()
        for cell in target.occupiedCells {
            for (dx, dy) in [(1, 0), (-1, 0), (0, 1), (0, -1)] {
                let p = GridPosition(x: cell.x + dx, y: cell.y + dy)
                if occupied.contains(p) || seen.contains(p) { continue }
                guard map.isPassable(p) else { continue }
                let probe = EntityPlacement(entityID: UInt64.max, origin: p,
                                            footprint: .unit)
                if SpatialSystem.collides(probe, with: buildings, in: map) { continue }
                seen.insert(p)
                result.append(p)
            }
        }
        return result.sorted {
            if $0.x != $1.x { return $0.x < $1.x }
            return $0.y < $1.y
        }
    }

    /// 从交货落点集合中选出离工人最近的一格，平局按坐标字典序。
    private static func dropoffPoint(
        for ownerID: PlayerID,
        kind: ResourceKind,
        near workerPosition: GridPosition,
        in state: GameState,
        catalog: ContentCatalog
    ) -> GridPosition? {
        return dropoffPoints(for: ownerID, kind: kind, in: state, catalog: catalog).min {
            let d1 = abs($0.x - workerPosition.x) + abs($0.y - workerPosition.y)
            let d2 = abs($1.x - workerPosition.x) + abs($1.y - workerPosition.y)
            if d1 != d2 { return d1 < d2 }
            if $0.x != $1.x { return $0.x < $1.x }
            return $0.y < $1.y
        }
    }

    /// 交货建筑：矿物与气体均送到 Command Center；气体优先要求 Refinery 已建成（由 requires 保证）。
    private static func dropoff(
        for ownerID: PlayerID,
        kind: ResourceKind,
        in state: GameState,
        catalog: ContentCatalog
    ) -> Entity? {
        let candidates = state.entities
            .filter { $0.ownerID == ownerID && catalog.unit($0.typeKey)?.isResourceDropoff == true }
            .sorted { $0.id < $1.id }
        guard let first = candidates.first else { return nil }
        if kind == .gas {
            guard state.entities.contains(where: {
                $0.ownerID == ownerID && catalog.unit($0.typeKey)?.isGasRefinery == true
            }) else { return nil }
        }
        return first
    }
}

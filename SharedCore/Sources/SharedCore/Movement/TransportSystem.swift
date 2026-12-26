import Foundation

/// 运输与空投系统（Phase 4）。
/// - 装载：乘客实体从世界移除（保留 vitals 与 typeKey 于 TransportState），记入装载状态。
/// - 卸载/空投：在落点周边寻找可通行空位重新放置；飞行运输机可越过障碍直飞空投点。
/// - 运输机被击毁：乘客在周边可通行格迫降，无落点则阵亡。
public enum TransportSystem {
    /// 装载时每个乘客占用的运输格数。
    public static let cargoSlotsPerPassenger = 1

    @discardableResult
    public static func issueLoad(
        transportID: EntityID,
        passengerID: EntityID,
        in state: inout GameState,
        catalog: ContentCatalog
    ) -> TransportResult {
        guard let transport = state.entity(withID: transportID),
              let tDef = catalog.unit(transport.typeKey),
              tDef.cargoSlots > 0, tDef.isFlying,
              state.vitals[transportID]?.isAlive == true else { return .invalidTransport }
        guard let passenger = state.entity(withID: passengerID),
              let pDef = catalog.unit(passenger.typeKey),
              !pDef.isBuilding, !pDef.isFlying,
              state.vitals[passengerID]?.isAlive == true else { return .invalidPassenger }
        guard passenger.ownerID == transport.ownerID else { return .notSameOwner }
        guard !state.transports.values.contains(where: {
            $0.passengers.contains { $0.entityID == passengerID }
        }) else { return .alreadyLoaded }
        // 装载半径 2 格（相邻与近距），避免单格拥挤时无法登机。
        guard manhattan(transport.position, passenger.position) <= 2 else { return .outOfRange }

        var ts = state.transports[transportID] ?? TransportState(transportID: transportID)
        guard ts.cargoUsed + cargoSlotsPerPassenger <= tDef.cargoSlots else {
            return .noCargoSpace
        }
        ts.add(TransportPassenger(entityID: passengerID, typeKey: passenger.typeKey),
               slots: cargoSlotsPerPassenger)
        state.transports[transportID] = ts

        // 乘客从世界中移除，但保留 vitals（仍存活），清除世界内命令与采集状态。
        state.entities.removeAll { $0.id == passengerID }
        state.movements.removeValue(forKey: passengerID)
        state.workerStates.removeValue(forKey: passengerID)
        state.productionStates.removeValue(forKey: passengerID)
        state.combatOrders.removeValue(forKey: passengerID)
        return .issued
    }

    /// 立即卸载（point == nil）或飞往指定空投点后卸载。
    @discardableResult
    public static func issueUnload(
        transportID: EntityID,
        at point: GridPosition? = nil,
        in state: inout GameState,
        catalog: ContentCatalog,
        occupancies: [EntityPlacement] = []
    ) -> TransportResult {
        guard let transport = state.entity(withID: transportID),
              let tDef = catalog.unit(transport.typeKey), tDef.cargoSlots > 0,
              state.vitals[transportID]?.isAlive == true else { return .invalidTransport }
        guard var ts = state.transports[transportID], !ts.passengers.isEmpty else { return .empty }

        if let point = point {
            guard let map = state.map, map.isInBounds(point), map.isPassable(point) else {
                return .invalidDropPoint
            }
            if transport.position != point {
                let move = MovementSystem.issueMove(
                    entityID: transportID, from: transport.position, to: point,
                    speed: tDef.speed, in: &state, occupancies: occupancies,
                    isFlying: tDef.isFlying)
                switch move {
                case .issued:
                    ts.unloadTarget = point
                    state.transports[transportID] = ts
                    return .issued
                case .noPath:
                    return .noPath
                default:
                    return .invalidDropPoint
                }
            }
        }
        return unloadNow(transportID: transportID, in: &state, catalog: catalog,
                         occupancies: occupancies)
    }

    /// 每 tick 检查到达空投点后自动卸载（在 MovementSystem 之后调用）。
    public static func advanceOneTick(
        in state: inout GameState,
        catalog: ContentCatalog,
        occupancies: [EntityPlacement] = []
    ) {
        let ids = state.transports.keys.sorted()
        for id in ids {
            guard let ts = state.transports[id],
                  let target = ts.unloadTarget,
                  !ts.passengers.isEmpty,
                  let transport = state.entity(withID: id),
                  state.vitals[id]?.isAlive == true else { continue }
            let movement = state.movements[id]
            let arrived = transport.position == target ||
                          (movement?.target == target &&
                           (movement?.status == .arrived || movement?.status == .blocked))
            if arrived {
                _ = unloadNow(transportID: id, in: &state, catalog: catalog,
                              occupancies: occupancies)
            }
        }
    }

    /// 运输机被击毁时释放乘客（由 CombatSystem.cleanupDeadEntities 调用）。
    public static func releaseCargo(
        of transportID: EntityID,
        in state: inout GameState,
        catalog: ContentCatalog
    ) {
        guard let ts = state.transports[transportID], !ts.passengers.isEmpty else { return }
        guard let transport = state.entity(withID: transportID) else { return }
        let center = transport.position
        let ownerID = transport.ownerID
        state.transports.removeValue(forKey: transportID)
        var used: Set<GridPosition> = []
        for passenger in ts.passengers {
            guard let p = freeLandingPosition(near: center, used: used,
                                              in: state, catalog: catalog) else {
                state.vitals[passenger.entityID]?.isAlive = false
                continue
            }
            used.insert(p)
            state.insertEntity(id: passenger.entityID, typeKey: passenger.typeKey,
                               ownerID: ownerID, position: p)
            state.vitals[passenger.entityID]?.cloaked = false
            state.vitals[passenger.entityID]?.detectedTicks = 0
        }
    }

    private static func unloadNow(
        transportID: EntityID,
        in state: inout GameState,
        catalog: ContentCatalog,
        occupancies: [EntityPlacement]
    ) -> TransportResult {
        guard let transport = state.entity(withID: transportID),
              var ts = state.transports[transportID], !ts.passengers.isEmpty else { return .empty }
        var used: Set<GridPosition> = []
        var remaining: [TransportPassenger] = []
        for passenger in ts.passengers {
            guard let landing = freeLandingPosition(near: transport.position, used: used,
                                                    in: state, catalog: catalog,
                                                    extraOccupancies: occupancies) else {
                remaining.append(passenger)
                continue
            }
            used.insert(landing)
            state.insertEntity(id: passenger.entityID, typeKey: passenger.typeKey,
                               ownerID: transport.ownerID, position: landing)
            state.vitals[passenger.entityID]?.cloaked = false
            state.vitals[passenger.entityID]?.detectedTicks = 0
        }
        if remaining.count == ts.passengers.count { return .invalidDropPoint }
        ts.passengers = remaining
        ts.cargoUsed = remaining.count * cargoSlotsPerPassenger
        ts.unloadTarget = nil
        if remaining.isEmpty { state.transports.removeValue(forKey: transportID) }
        else { state.transports[transportID] = ts }
        return .issued
    }

    private static func freeLandingPosition(
        near origin: GridPosition,
        used: Set<GridPosition>,
        in state: GameState,
        catalog: ContentCatalog,
        extraOccupancies: [EntityPlacement] = []
    ) -> GridPosition? {
        guard let map = state.map else { return nil }
        var blocked = Set(extraOccupancies.flatMap { $0.occupiedCells })
        for e in state.entities {
            if let def = catalog.unit(e.typeKey), def.isBuilding {
                blocked.formUnion(EntityPlacement(entityID: e.id, origin: e.position,
                                                  footprint: def.footprint).occupiedCells)
            }
        }
        blocked.formUnion(used)
        let entityPositions = Set(state.entities.map { $0.position })
        // 先选原点，再按固定偏移螺旋扩展，保证确定性。
        let offsets: [(Int, Int)] = [
            (0, 0), (1, 0), (0, 1), (-1, 0), (0, -1),
            (1, 1), (-1, 1), (1, -1), (-1, -1),
            (2, 0), (-2, 0), (0, 2), (0, -2)
        ]
        for (dx, dy) in offsets {
            let p = GridPosition(x: origin.x + dx, y: origin.y + dy)
            guard map.isPassable(p), !blocked.contains(p), !entityPositions.contains(p) else { continue }
            return p
        }
        return nil
    }

    private static func manhattan(_ a: GridPosition, _ b: GridPosition) -> Int {
        return abs(a.x - b.x) + abs(a.y - b.y)
    }
}

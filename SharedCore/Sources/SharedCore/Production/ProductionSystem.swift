import Foundation

public enum ProductionResult: Error, Equatable, CustomStringConvertible {
    case issued
    case invalidProducer
    case invalidTypeKey
    case insufficientResources
    case insufficientSupply
    case missingPrerequisite
    case occupied
    case noBuilder
    case alreadyBusy
    case alreadyCompleted
    case invalidResearchBuilding
    case invalidPosition

    public var description: String {
        switch self {
        case .issued: return "指令已下发"
        case .invalidProducer: return "生产建筑或工人无效"
        case .invalidTypeKey: return "未知的内容 typeKey"
        case .insufficientResources: return "资源不足"
        case .insufficientSupply: return "人口不足"
        case .missingPrerequisite: return "科技/建筑前置未满足"
        case .occupied: return "目标位置不可建造"
        case .noBuilder: return "缺少建造工人"
        case .alreadyBusy: return "该建筑或玩家已有进行中的任务"
        case .alreadyCompleted: return "该升级已完成"
        case .invalidResearchBuilding: return "研究建筑不匹配"
        case .invalidPosition: return "建造位置非法"
        }
    }
}

public enum ProductionEvent: Equatable, Sendable {
    case unitProduced(entityID: EntityID, typeKey: String)
    case buildingCompleted(entityID: EntityID, typeKey: String)
    case researchCompleted(playerID: PlayerID, upgradeKey: String)
}

/// 建造、生产与科技研究系统。所有资源/人口校验复用 EconomySystem，占格校验复用 SpatialSystem。
public enum ProductionSystem {
    /// 从生产建筑训练单位。
    @discardableResult
    public static func issueTrain(
        typeKey: String,
        from buildingID: EntityID,
        in state: inout GameState,
        catalog: ContentCatalog
    ) -> ProductionResult {
        guard let def = catalog.unit(typeKey), !def.isBuilding else { return .invalidTypeKey }
        guard let building = state.entity(withID: buildingID),
              let bDef = catalog.unit(building.typeKey), bDef.isBuilding,
              bDef.key == def.producedAt,
              state.vitals[buildingID]?.isAlive == true else { return .invalidProducer }
        guard state.productionStates[buildingID] == nil else { return .alreadyBusy }
        guard prerequisitesMet(def.requires, ownerID: building.ownerID, in: state) else {
            return .missingPrerequisite
        }
        guard let eco = state.economies[building.ownerID], eco.resources.covers(def.cost) else {
            return .insufficientResources
        }
        guard EconomySystem.canUseSupply(def.supply, in: eco) else {
            return .insufficientSupply
        }
        var updated = eco
        do {
            try EconomySystem.spend(def.cost, from: &updated)
        } catch { return .insufficientResources }
        state.economies[building.ownerID] = updated
        state.productionStates[buildingID] = ProductionState(
            buildingID: buildingID, typeKey: typeKey,
            remainingTicks: def.buildTicks, totalTicks: def.buildTicks, isBuilding: false)
        return .issued
    }

    /// 派工人建造建筑。建造完成时按预分配 ID 落位。
    @discardableResult
    public static func issueBuild(
        typeKey: String,
        at origin: GridPosition,
        builderID: EntityID,
        in state: inout GameState,
        catalog: ContentCatalog,
        occupancies: [EntityPlacement] = [],
        occupancyIndex: OccupancyIndex? = nil
    ) -> ProductionResult {
        guard let def = catalog.unit(typeKey), def.isBuilding else { return .invalidTypeKey }
        guard let builder = state.entity(withID: builderID),
              let bDef = catalog.unit(builder.typeKey), bDef.isWorker,
              state.vitals[builderID]?.isAlive == true else { return .noBuilder }
        guard let map = state.map, map.isInBounds(origin) else { return .invalidPosition }
        guard prerequisitesMet(def.requires, ownerID: builder.ownerID, in: state) else {
            return .missingPrerequisite
        }
        guard let eco = state.economies[builder.ownerID], eco.resources.covers(def.cost) else {
            return .insufficientResources
        }
        let reservedID = state.nextEntityID
        // 预分配 ID 立即推进分配器：同一 tick 内下发多个建造指令时避免覆盖彼此的进度键。
        state.nextEntityID += 1
        let placement = EntityPlacement(entityID: reservedID, origin: origin, footprint: def.footprint)
        let existing = state.entities.compactMap { e -> EntityPlacement? in
            guard let d = catalog.unit(e.typeKey), d.isBuilding else { return nil }
            return EntityPlacement(entityID: e.id, origin: e.position, footprint: d.footprint)
        }
        let placeable: Bool
        if let index = occupancyIndex {
            placeable = SpatialSystem.canPlace(placement, index: index, in: map)
        } else {
            placeable = SpatialSystem.canPlace(placement, among: existing + occupancies, in: map)
        }
        guard placeable else { return .occupied }
        var updated = eco
        do {
            try EconomySystem.spend(def.cost, from: &updated)
        } catch { return .insufficientResources }
        state.economies[builder.ownerID] = updated
        state.productionStates[reservedID] = ProductionState(
            buildingID: reservedID, typeKey: typeKey,
            remainingTicks: def.buildTicks, totalTicks: def.buildTicks,
            isBuilding: true, origin: origin, builderID: builderID)
        return .issued
    }

    /// 研究升级/科技。
    @discardableResult
    public static func issueResearch(
        upgradeKey: String,
        playerID: PlayerID,
        buildingID: EntityID,
        in state: inout GameState,
        catalog: ContentCatalog
    ) -> ProductionResult {
        guard let up = catalog.upgrade(upgradeKey) else { return .invalidTypeKey }
        guard let building = state.entity(withID: buildingID),
              building.ownerID == playerID,
              catalog.unit(building.typeKey)?.key == up.building,
              state.vitals[buildingID]?.isAlive == true else { return .invalidResearchBuilding }
        guard state.researchStates[playerID] == nil else { return .alreadyBusy }
        let tech = state.techState(for: playerID)
        guard tech.level(of: upgradeKey) < up.maxLevel else { return .alreadyCompleted }
        guard prerequisitesMet(up.requires, ownerID: playerID, in: state) else {
            return .missingPrerequisite
        }
        guard let eco = state.economies[playerID], eco.resources.covers(up.cost) else {
            return .insufficientResources
        }
        var updated = eco
        do {
            try EconomySystem.spend(up.cost, from: &updated)
        } catch { return .insufficientResources }
        state.economies[playerID] = updated
        state.researchStates[playerID] = ResearchState(
            playerID: playerID, upgradeKey: upgradeKey,
            remainingTicks: up.researchTicks, totalTicks: up.researchTicks)
        return .issued
    }

    /// 推进一个 tick，返回本 tick 完成的事件（按 ID 升序，确定性）。
    @discardableResult
    public static func advanceOneTick(
        in state: inout GameState,
        catalog: ContentCatalog,
        occupancies: [EntityPlacement] = []
    ) -> [ProductionEvent] {
        var events: [ProductionEvent] = []

        // 研究进度
        let playerIDs = state.researchStates.keys.sorted()
        for pid in playerIDs {
            guard var rs = state.researchStates[pid],
                  let up = catalog.upgrade(rs.upgradeKey) else {
                state.researchStates.removeValue(forKey: pid)
                continue
            }
            rs.remainingTicks -= 1
            if rs.remainingTicks <= 0 {
                var tech = state.techState(for: pid)
                if up.maxLevel > 1 {
                    tech.addLevel(of: up.key)
                } else {
                    tech.completeTech(up.key)
                }
                state.techStates[pid] = tech
                state.researchStates.removeValue(forKey: pid)
                events.append(.researchCompleted(playerID: pid, upgradeKey: up.key))
            } else {
                state.researchStates[pid] = rs
            }
        }

        // 生产与建造进度
        let buildingIDs = state.productionStates.keys.sorted()
        for id in buildingIDs {
            guard var ps = state.productionStates[id],
                  let def = catalog.unit(ps.typeKey) else {
                state.productionStates.removeValue(forKey: id)
                continue
            }
            ps.remainingTicks -= 1
            if ps.remainingTicks > 0 {
                state.productionStates[id] = ps
                continue
            }
            state.productionStates.removeValue(forKey: id)

            if ps.isBuilding {
                guard let origin = ps.origin,
                      let builder = ps.builderID.flatMap({ state.entity(withID: $0) }) else { continue }
                state.insertEntity(id: ps.buildingID, typeKey: ps.typeKey,
                                   ownerID: builder.ownerID, position: origin)
                if ContentBootstrap.registerEntity(ps.buildingID, typeKey: ps.typeKey,
                                                   ownerID: builder.ownerID,
                                                   in: &state, catalog: catalog) {
                    events.append(.buildingCompleted(entityID: ps.buildingID, typeKey: ps.typeKey))
                }
            } else {
                guard let producer = state.entity(withID: id) else { continue }
                let ownerID = producer.ownerID
                guard var eco = state.economies[ownerID],
                      EconomySystem.canUseSupply(def.supply, in: eco) else { continue }
                let pos = spawnPosition(near: producer.position, in: state,
                                        catalog: catalog, occupancies: occupancies)
                let newID = state.addEntity(typeKey: ps.typeKey, ownerID: ownerID, position: pos)
                if ContentBootstrap.registerEntity(newID, typeKey: ps.typeKey,
                                                   ownerID: ownerID, in: &state, catalog: catalog) {
                    events.append(.unitProduced(entityID: newID, typeKey: ps.typeKey))
                } else {
                    // 人口在排队期间发生变化：回滚并退款，不产生幽灵单位。
                    state.removeEntity(newID)
                    _ = EconomySystem.add(def.cost, to: &eco)
                    state.economies[ownerID] = eco
                }
            }
        }
        return events
    }

    /// 前置条件检查（建筑完成或科技完成均记入 PlayerTechState）。
    public static func prerequisitesMet(
        _ requires: [String],
        ownerID: PlayerID,
        in state: GameState
    ) -> Bool {
        let tech = state.techState(for: ownerID)
        return requires.allSatisfy { tech.hasTech($0) }
    }

    private static let spawnOffsets: [(Int, Int)] = [
        (0, 1), (1, 0), (-1, 0), (0, -1),
        (1, 1), (-1, 1), (1, -1), (-1, -1),
        (0, 2), (2, 0), (-2, 0), (0, -2)
    ]

    private static func spawnPosition(
        near producer: GridPosition,
        in state: GameState,
        catalog: ContentCatalog,
        occupancies: [EntityPlacement]
    ) -> GridPosition {
        guard let map = state.map else { return producer }
        let occupied = Set(occupancies.flatMap { $0.occupiedCells })
        for (dx, dy) in spawnOffsets {
            let p = GridPosition(x: producer.x + dx, y: producer.y + dy)
            guard map.isPassable(p), !occupied.contains(p) else { continue }
            let candidate = EntityPlacement(entityID: 0, origin: p, footprint: .unit)
            if !state.entities.contains(where: { $0.position == p }) &&
               !SpatialSystem.collides(candidate, with: occupancies, in: map) {
                return p
            }
        }
        return producer
    }
}

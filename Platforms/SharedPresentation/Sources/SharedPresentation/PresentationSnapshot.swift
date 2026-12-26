import Foundation
import SharedCore

/// 迷雾三态：不可见（黑）/ 已探索（灰）/ 当前可见（亮）。
public enum FogVisibility: String, Codable, Equatable, Sendable {
    case hidden, explored, visible
}

public struct RenderTile: Codable, Equatable, Sendable {
    public let x: Int
    public let y: Int
    public let terrain: TerrainType
    public let elevation: Int
    public let fog: FogVisibility
    public let isRamp: Bool
    public let isCreep: Bool
}

public struct RenderResourceNode: Codable, Equatable, Sendable {
    public let id: UInt64
    public let kind: ResourceKind
    public let x: Int
    public let y: Int
    public let remaining: Int
    public let fog: FogVisibility
}

public struct RenderUnit: Codable, Equatable, Sendable {
    public let id: EntityID
    public let typeKey: String
    public let name: String
    public let ownerID: PlayerID
    public let race: Race
    public let x: Int
    public let y: Int
    public let isBuilding: Bool
    public let isWorker: Bool
    public let isFlying: Bool
    public let footprintWidth: Int
    public let footprintHeight: Int
    public let hp: Double
    public let maxHp: Double
    public let shields: Double
    public let maxShields: Double
    public let energy: Double
    public let cloaked: Bool
    public let burrowed: Bool
    public let selected: Bool
    /// 生产/建造进度 0...1；无进度时为 nil。
    public let buildProgress: Double?
    /// 状态效果标记，供渲染层绘制图标/着色。
    public let statusFlags: [String]
    public let fog: FogVisibility
}

public struct RenderOverlay: Codable, Equatable, Sendable {
    public enum Kind: String, Codable, Equatable, Sendable {
        case selectionBox
        case moveMarker
        case attackMarker
        case buildPlacement
        case abilityRadius
    }

    public let kind: Kind
    public let rect: ScreenRect?
    public let position: GridPosition?
    public let radius: Int
    public let valid: Bool
}

public struct MinimapBlip: Codable, Equatable, Sendable {
    public let x: Int
    public let y: Int
    public let ownerID: PlayerID?
    public let kind: String   // "unit" / "building" / "mineral" / "gas"
}

public struct MinimapData: Codable, Equatable, Sendable {
    public let width: Int
    public let height: Int
    public let terrain: [TerrainType]
    public let fog: [FogVisibility]
    public let blips: [MinimapBlip]
    public let viewport: MapRect
}

/// 渲染层消费的完整帧快照。只读值类型；渲染器绝不写回核心状态。
public struct PresentationSnapshot: Codable, Equatable, Sendable {
    public let tick: UInt64
    public let mapWidth: Int
    public let mapHeight: Int
    public let camera: CameraState
    public let tiles: [RenderTile]
    public let nodes: [RenderResourceNode]
    public let entities: [RenderUnit]
    public let animations: [AnimationEvent]
    public let overlays: [RenderOverlay]
    public let minimap: MinimapData
    public let viewerPlayerID: PlayerID

    public var entityCount: Int { entities.count }
    public var tileCount: Int { tiles.count }
}

/// 从 GameState 构建表现层帧快照（唯一数据源，无第二套模拟逻辑）。
public enum SnapshotBuilder {
    public static func build(
        state: GameState,
        catalog: ContentCatalog,
        camera: CameraState,
        selection: SelectionState,
        viewerPlayerID: PlayerID,
        tick: UInt64? = nil,
        animations: [AnimationEvent] = [],
        overlays: [RenderOverlay] = []
    ) -> PresentationSnapshot {
        let mapWidth = state.map?.width ?? 0
        let mapHeight = state.map?.height ?? 0
        var effectiveCamera = camera
        effectiveCamera.clamp(mapWidth: max(1, mapWidth), mapHeight: max(1, mapHeight))
        let bounds = effectiveCamera.visibleCellBounds(mapWidth: mapWidth, mapHeight: mapHeight)

        var tiles: [RenderTile] = []
        var visibleSet = Set<GridPosition>()
        var exploredSet = Set<GridPosition>()
        if let map = state.map {
            let rules = state.activeMapRules
            for y in bounds.minY...bounds.maxY {
                for x in bounds.minX...bounds.maxX {
                    let p = GridPosition(x: x, y: y)
                    guard let terrain = map.terrain(at: p) else { continue }
                    let visible = FogOfWarSystem.isPositionVisible(p, to: viewerPlayerID, in: state)
                    let explored = FogOfWarSystem.isPositionExplored(p, to: viewerPlayerID, in: state)
                    let fog: FogVisibility = visible ? .visible : (explored ? .explored : .hidden)
                    if visible { visibleSet.insert(p) }
                    if explored { exploredSet.insert(p) }
                    tiles.append(RenderTile(x: x, y: y, terrain: terrain,
                                            elevation: terrain.elevation,
                                            fog: fog,
                                            isRamp: rules.isRamp(p),
                                            isCreep: rules.isCreep(p)))
                }
            }
        }

        var nodes: [RenderResourceNode] = []
        for node in state.resourceNodes where node.remaining > 0 {
            let visible = FogOfWarSystem.isPositionVisible(node.position,
                                                           to: viewerPlayerID, in: state)
            let explored = FogOfWarSystem.isPositionExplored(node.position,
                                                             to: viewerPlayerID, in: state)
            // 资源节点一经探索即在小地图/地图上保留位置（灰区可见），符合 RTS 惯例。
            guard visible || explored else { continue }
            nodes.append(RenderResourceNode(id: node.id, kind: node.kind,
                                            x: node.position.x, y: node.position.y,
                                            remaining: node.remaining,
                                            fog: visible ? .visible : .explored))
        }
        nodes.sort { $0.id < $1.id }

        let selected = Set(selection.entityIDs)
        var units: [RenderUnit] = []
        for entity in state.entities.sorted(by: { $0.id < $1.id }) {
            guard FogOfWarSystem.isEntityVisible(entity.id, to: viewerPlayerID,
                                                 in: state, catalog: catalog) else { continue }
            guard let def = catalog.unit(entity.typeKey) else { continue }
            let vitals = state.vitals[entity.id]
            let posVisible = visibleSet.contains(entity.position)
            let explored = exploredSet.contains(entity.position)
            let fog: FogVisibility = entity.ownerID == viewerPlayerID || posVisible
                ? .visible : (explored ? .explored : .hidden)
            guard fog != .hidden else { continue }
            let prod = state.productionStates[entity.id]
            var progress: Double?
            if let prod = prod, prod.totalTicks > 0 {
                progress = min(1.0, max(0.0,
                    Double(prod.totalTicks - prod.remainingTicks) / Double(prod.totalTicks)))
            }
            var flags: [String] = []
            if let v = vitals {
                if v.stunTicks > 0 { flags.append("stun") }
                if v.stasisTicks > 0 { flags.append("stasis") }
                if v.stimTicks > 0 { flags.append("stim") }
                if v.lockdownTicks > 0 { flags.append("lockdown") }
                if v.plagueTicks > 0 { flags.append("plague") }
                if v.ensnareTicks > 0 { flags.append("ensnare") }
                if v.stormTicks > 0 { flags.append("storm") }
                if v.detectedTicks > 0 { flags.append("detected") }
            }
            if let w = state.workerStates[entity.id], w.cargoMinerals + w.cargoGas > 0 {
                flags.append("carrying")
            }
            if let tr = state.transports[entity.id], !tr.passengers.isEmpty {
                flags.append("loaded")
            }
            units.append(RenderUnit(
                id: entity.id, typeKey: entity.typeKey, name: def.name,
                ownerID: entity.ownerID, race: def.race,
                x: entity.position.x, y: entity.position.y,
                isBuilding: def.isBuilding, isWorker: def.isWorker,
                isFlying: def.isFlying,
                footprintWidth: def.footprint.width, footprintHeight: def.footprint.height,
                hp: vitals?.hp ?? Double(def.hp), maxHp: vitals?.maxHp ?? Double(def.hp),
                shields: vitals?.shields ?? Double(def.shields),
                maxShields: vitals?.maxShields ?? Double(def.shields),
                energy: vitals?.energy ?? 0,
                cloaked: vitals?.cloaked ?? false,
                burrowed: vitals?.burrowed ?? false,
                selected: selected.contains(entity.id),
                buildProgress: progress,
                statusFlags: flags.sorted(),
                fog: fog
            ))
        }

        let minimap = buildMinimap(state: state, tiles: tiles, nodes: nodes,
                                   units: units, camera: effectiveCamera,
                                   viewerPlayerID: viewerPlayerID)
        return PresentationSnapshot(
            tick: tick ?? state.tick,
            mapWidth: mapWidth, mapHeight: mapHeight,
            camera: effectiveCamera,
            tiles: tiles, nodes: nodes, entities: units,
            animations: animations.sorted { $0.id < $1.id },
            overlays: overlays,
            minimap: minimap,
            viewerPlayerID: viewerPlayerID
        )
    }

    private static func buildMinimap(
        state: GameState,
        tiles: [RenderTile],
        nodes: [RenderResourceNode],
        units: [RenderUnit],
        camera: CameraState,
        viewerPlayerID: PlayerID
    ) -> MinimapData {
        let w = state.map?.width ?? 0
        let h = state.map?.height ?? 0
        var flatTerrain = Array(repeating: TerrainType.plain, count: w * h)
        var flatFog = Array(repeating: FogVisibility.hidden, count: w * h)
        for t in tiles {
            let idx = t.y * w + t.x
            guard idx >= 0 && idx < flatTerrain.count else { continue }
            flatTerrain[idx] = t.terrain
            flatFog[idx] = t.fog
        }
        var blips: [MinimapBlip] = []
        for n in nodes {
            blips.append(MinimapBlip(x: n.x, y: n.y, ownerID: nil,
                                     kind: n.kind == .mineral ? "mineral" : "gas"))
        }
        for u in units where u.fog == .visible {
            blips.append(MinimapBlip(x: u.x, y: u.y, ownerID: u.ownerID,
                                     kind: u.isBuilding ? "building" : "unit"))
        }
        blips.sort {
            if $0.x != $1.x { return $0.x < $1.x }
            if $0.y != $1.y { return $0.y < $1.y }
            return ($0.ownerID ?? -1) < ($1.ownerID ?? -1)
        }
        _ = viewerPlayerID
        return MinimapData(width: w, height: h, terrain: flatTerrain,
                           fog: flatFog, blips: blips,
                           viewport: camera.visibleMapRect)
    }
}

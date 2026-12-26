import Foundation
import SharedCore

/// 屏幕命中测试与框选解析（只读取 GameState，不修改核心）。
public enum SelectionResolver {
    /// 单击命中：优先命中可见己方单位 > 可见敌方单位 > 建筑 > 资源节点。
    public static func entity(
        at screen: ScreenPoint,
        camera: CameraState,
        state: GameState,
        catalog: ContentCatalog,
        viewerPlayerID: PlayerID
    ) -> Entity? {
        let grid = camera.grid(at: screen)
        let candidates = state.entities.sorted { a, b in
            // 绘制顺序：建筑在下、单位在上；同层按 y 再按 id 排序。
            let da = catalog.unit(a.typeKey)
            let db = catalog.unit(b.typeKey)
            let ba = da?.isBuilding ?? false
            let bb = db?.isBuilding ?? false
            if ba != bb { return ba } // false (unit) 排在后面绘制 → 后绘制优先命中
            if a.position.y != b.position.y { return a.position.y < b.position.y }
            return a.id < b.id
        }
        for entity in candidates.reversed() {
            guard FogOfWarSystem.isEntityVisible(entity.id, to: viewerPlayerID,
                                                 in: state, catalog: catalog) else { continue }
            guard let def = catalog.unit(entity.typeKey) else { continue }
            let w = def.isBuilding ? def.footprint.width : 1
            let h = def.isBuilding ? def.footprint.height : 1
            if grid.x >= entity.position.x && grid.x < entity.position.x + w &&
               grid.y >= entity.position.y && grid.y < entity.position.y + h {
                return entity
            }
        }
        return nil
    }

    public static func resourceNode(
        at screen: ScreenPoint,
        camera: CameraState,
        state: GameState,
        viewerPlayerID: PlayerID
    ) -> ResourceNode? {
        let grid = camera.grid(at: screen)
        return state.resourceNodes
            .filter { $0.remaining > 0 && $0.position == grid &&
                FogOfWarSystem.isPositionExplored(grid, to: viewerPlayerID, in: state) }
            .sorted { $0.id < $1.id }
            .first
    }

    /// 框选己方单位（默认不含建筑；若框内无可移动单位则回退为框内建筑）。
    public static func entities(
        in rect: ScreenRect,
        camera: CameraState,
        state: GameState,
        catalog: ContentCatalog,
        ownerID: PlayerID,
        includeBuildings: Bool = false
    ) -> [EntityID] {
        let tl = camera.grid(at: ScreenPoint(x: rect.minX, y: rect.minY))
        let br = camera.grid(at: ScreenPoint(x: rect.maxX, y: rect.maxY))
        let region = MapRegion(minX: tl.x, minY: tl.y, maxX: br.x, maxY: br.y)
        let own = state.entities.filter { $0.ownerID == ownerID && region.contains($0.position) }
        let mobile = own.filter { catalog.unit($0.typeKey)?.isBuilding == false }
        let selected = includeBuildings ? own : (mobile.isEmpty ? own.filter {
            catalog.unit($0.typeKey)?.isBuilding == true
        } : mobile)
        return SelectionState.uniqueSorted(selected.map { $0.id })
    }

    /// 双击：选中视野内同类型己方单位（上限 count，避免全图选中）。
    public static func sameTypeVisible(
        typeKey: String,
        state: GameState,
        catalog: ContentCatalog,
        ownerID: PlayerID,
        limit: Int = 24
    ) -> [EntityID] {
        let ids = state.entities
            .filter { $0.ownerID == ownerID && $0.typeKey == typeKey &&
                FogOfWarSystem.isPositionVisible($0.position, to: ownerID, in: state) }
            .sorted { $0.id < $1.id }
            .prefix(limit)
            .map { $0.id }
        return Array(ids)
    }
}

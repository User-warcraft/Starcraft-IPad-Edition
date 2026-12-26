import SpriteKit
import SharedCore
import SharedPresentation

/// SpriteKit 渲染器：只读 SharedPresentation 的 PresentationSnapshot。
/// 地形层按坐标缓存，单位层按实体 ID 缓存，避免每帧全量重建。
final class GameScene: SKScene, SceneRendering {
    private let terrainLayer = SKNode()
    private let resourceLayer = SKNode()
    private let unitLayer = SKNode()
    private let effectLayer = SKNode()
    private let overlayLayer = SKNode()

    private var tileNodes: [String: SKSpriteNode] = [:]
    private var unitNodes: [EntityID: SKNode] = [:]
    private var resourceNodes: [UInt64: SKNode] = [:]
    private var lastTick: UInt64 = 0

    override func didMove(to view: SKView) {
        backgroundColor = SKColor(red: 0.06, green: 0.07, blue: 0.09, alpha: 1.0)
        addChild(terrainLayer)
        addChild(resourceLayer)
        addChild(unitLayer)
        addChild(effectLayer)
        addChild(overlayLayer)
    }

    func render(snapshot: PresentationSnapshot) {
        lastTick = snapshot.tick
        let tile = snapshot.camera.tileScreenSize
        let toScene: (ScreenPoint) -> CGPoint = { p in
            CGPoint(x: p.x, y: snapshot.camera.viewportHeight - p.y)
        }

        // 1. 地形 + 迷雾（按格缓存）
        var seenTiles = Set<String>()
        for t in snapshot.tiles {
            let key = "\(t.x),\(t.y)"
            seenTiles.insert(key)
            let node: SKSpriteNode
            if let cached = tileNodes[key] {
                node = cached
            } else {
                node = SKSpriteNode(color: .clear, size: CGSize(width: tile, height: tile))
                node.anchorPoint = CGPoint(x: 0, y: 0)
                let fog = SKSpriteNode(color: .black, size: CGSize(width: tile, height: tile))
                fog.name = "fog"
                fog.anchorPoint = CGPoint(x: 0, y: 0)
                fog.zPosition = 10
                node.addChild(fog)
                terrainLayer.addChild(node)
                tileNodes[key] = node
            }
            node.size = CGSize(width: tile, height: tile)
            node.color = terrainColor(t.terrain)
            node.position = toScene(snapshot.camera.screen(for: GridPosition(x: t.x, y: t.y)))
                .applying(CGAffineTransform(translationX: -tile / 2.0, y: -tile / 2.0))
            if let fog = node.childNode(withName: "fog") as? SKSpriteNode {
                fog.size = node.size
                fog.color = t.isCreep ? SKColor(red: 0.22, green: 0.05, blue: 0.20, alpha: 1) : .black
                fog.alpha = fogAlpha(t.fog)
            }
        }
        for key in tileNodes.keys where !seenTiles.contains(key) {
            tileNodes.removeValue(forKey: key)?.removeFromParent()
        }

        // 2. 资源节点（探索后即显示）
        var seenResources = Set<UInt64>()
        for r in snapshot.nodes {
            seenResources.insert(r.id)
            let node = resourceNodes[r.id] ?? makeResourceNode(r.kind)
            resourceNodes[r.id] = node
            let size = tile * 0.7
            node.setScale(size / 20.0)
            node.alpha = r.fog == .visible ? 1.0 : 0.45
            node.position = toScene(snapshot.camera.screen(for: GridPosition(x: r.x, y: r.y)))
        }
        for id in resourceNodes.keys where !seenResources.contains(id) {
            resourceNodes.removeValue(forKey: id)?.removeFromParent()
        }

        // 3. 单位/建筑（按实体 ID 缓存）
        var seenUnits = Set<EntityID>()
        for u in snapshot.entities {
            seenUnits.insert(u.id)
            let node = unitNodes[u.id] ?? makeUnitNode(u)
            unitNodes[u.id] = node
            updateUnitNode(node, unit: u, snapshot: snapshot, tile: tile, toScene: toScene)
        }
        for id in unitNodes.keys where !seenUnits.contains(id) {
            unitNodes.removeValue(forKey: id)?.removeFromParent()
        }

        // 4. 动画与命令覆盖层（每帧重建，数量有限）
        effectLayer.removeAllChildren()
        for anim in snapshot.animations {
            let radius = tile * (0.4 + 0.8 * (anim.progress ?? 0))
            let ring = SKShapeNode(circleOfRadius: max(2, radius))
            ring.strokeColor = animationColor(anim.kind)
            ring.lineWidth = 2
            ring.fillColor = .clear
            ring.alpha = max(0.0, 1.0 - (anim.progress ?? 0))
            ring.position = toScene(snapshot.camera.screen(for: anim.position))
            effectLayer.addChild(ring)
        }
        overlayLayer.removeAllChildren()
        for overlay in snapshot.overlays {
            // 原版 SC1 惯例：攻击标记始终为红色；其余覆盖层有效青色/无效红色。
            let isAttack = overlay.kind == .attackMarker
            let color: SKColor = isAttack ? .red : (overlay.valid ? .cyan : .red)
            if let rect = overlay.rect {
                let p = toScene(ScreenPoint(x: rect.minX, y: rect.minY))
                let shape = SKShapeNode(rect: CGRect(x: p.x, y: p.y - rect.height,
                                                     width: rect.width, height: rect.height))
                shape.strokeColor = color
                shape.lineWidth = 1.5
                shape.fillColor = color.withAlphaComponent(0.10)
                overlayLayer.addChild(shape)
            }
            if let pos = overlay.position {
                let marker = SKShapeNode(circleOfRadius: max(4, tile * 0.35))
                marker.strokeColor = color
                marker.fillColor = .clear
                marker.lineWidth = 2
                marker.position = toScene(snapshot.camera.screen(for: pos))
                overlayLayer.addChild(marker)
            }
        }
    }

    private func makeResourceNode(_ kind: ResourceKind) -> SKNode {
        let node = SKShapeNode()
        let path = CGMutablePath()
        path.move(to: CGPoint(x: 0, y: 10))
        path.addLine(to: CGPoint(x: 10, y: 0))
        path.addLine(to: CGPoint(x: 0, y: -10))
        path.addLine(to: CGPoint(x: -10, y: 0))
        path.closeSubpath()
        node.path = path
        node.fillColor = kind == .mineral
            ? SKColor(red: 0.25, green: 0.78, blue: 0.92, alpha: 1)
            : SKColor(red: 0.28, green: 0.82, blue: 0.35, alpha: 1)
        node.strokeColor = .white
        node.lineWidth = 1
        resourceLayer.addChild(node)
        return node
    }

    private func makeUnitNode(_ unit: RenderUnit) -> SKNode {
        let root = SKNode()
        let body = SKSpriteNode(color: .gray, size: CGSize(width: 20, height: 20))
        body.name = "body"
        body.zPosition = 2
        root.addChild(body)

        let selection = SKShapeNode(rect: CGRect(x: -12, y: -12, width: 24, height: 24))
        selection.name = "selection"
        selection.strokeColor = .cyan
        selection.lineWidth = 2
        selection.fillColor = .clear
        selection.isHidden = true
        selection.zPosition = 3
        root.addChild(selection)

        let hpBack = SKSpriteNode(color: SKColor.black.withAlphaComponent(0.7),
                                  size: CGSize(width: 24, height: 3))
        hpBack.name = "hpBack"
        hpBack.position = CGPoint(x: 0, y: -14)
        hpBack.zPosition = 4
        root.addChild(hpBack)

        let hpFill = SKSpriteNode(color: .green, size: CGSize(width: 24, height: 3))
        hpFill.name = "hpFill"
        hpFill.anchorPoint = CGPoint(x: 0, y: 0.5)
        hpFill.position = CGPoint(x: -12, y: -14)
        hpFill.zPosition = 5
        root.addChild(hpFill)

        let progress = SKSpriteNode(color: .orange, size: CGSize(width: 24, height: 2))
        progress.name = "progress"
        progress.anchorPoint = CGPoint(x: 0, y: 0.5)
        progress.position = CGPoint(x: -12, y: -18)
        progress.isHidden = true
        progress.zPosition = 5
        root.addChild(progress)

        unitLayer.addChild(root)
        return root
    }

    private func updateUnitNode(_ node: SKNode, unit: RenderUnit,
                                snapshot: PresentationSnapshot, tile: Double,
                                toScene: (ScreenPoint) -> CGPoint) {
        let w = tile * Double(unit.footprintWidth) - 4
        let h = tile * Double(unit.footprintHeight) - 4
        let centerOffset = CGPoint(x: (Double(unit.footprintWidth) - 1) * tile / 2.0,
                                   y: -(Double(unit.footprintHeight) - 1) * tile / 2.0)
        let base = toScene(snapshot.camera.screen(for: GridPosition(x: unit.x, y: unit.y)))
        node.position = CGPoint(x: base.x + centerOffset.x, y: base.y + centerOffset.y)
        node.alpha = unit.fog == .visible ? 1.0 : 0.5
        node.zPosition = unit.isBuilding ? 1 : 5

        if let body = node.childNode(withName: "body") as? SKSpriteNode {
            body.size = CGSize(width: max(8, w), height: max(8, h))
            body.color = ownerColor(unit.ownerID, isBuilding: unit.isBuilding)
            body.colorBlendFactor = 1.0
        }
        if let selection = node.childNode(withName: "selection") as? SKShapeNode {
            selection.isHidden = !unit.selected
            // 原版 SC1 惯例：己方选中框绿色、敌方红色
            selection.strokeColor = unit.ownerID == snapshot.viewerPlayerID
                ? SKColor(red: 0.15, green: 0.85, blue: 0.25, alpha: 1)
                : SKColor(red: 0.90, green: 0.20, blue: 0.15, alpha: 1)
            selection.path = CGPath(rect: CGRect(x: -max(8, w) / 2 - 2,
                                                 y: -max(8, h) / 2 - 2,
                                                 width: max(8, w) + 4,
                                                 height: max(8, h) + 4),
                                    transform: nil)
        }
        if let hpFill = node.childNode(withName: "hpFill") as? SKSpriteNode {
            let ratio = unit.maxHp > 0 ? min(1.0, max(0.0, unit.hp / unit.maxHp)) : 0
            hpFill.size = CGSize(width: 24 * ratio, height: 3)
            hpFill.color = ratio > 0.5 ? .green : (ratio > 0.25 ? .orange : .red)
        }
        if let progress = node.childNode(withName: "progress") as? SKSpriteNode {
            progress.isHidden = unit.buildProgress == nil
            if let p = unit.buildProgress {
                progress.size = CGSize(width: 24 * min(1.0, max(0.0, p)), height: 2)
            }
        }
    }

    /// jungle world 色调（贴近原版 Episode 1 地表）：棕绿草地、土色高地
    private func terrainColor(_ terrain: TerrainType) -> SKColor {
        switch terrain {
        case .plain: return SKColor(red: 0.30, green: 0.35, blue: 0.18, alpha: 1)
        case .lowGround: return SKColor(red: 0.25, green: 0.30, blue: 0.15, alpha: 1)
        case .highGround: return SKColor(red: 0.44, green: 0.41, blue: 0.27, alpha: 1)
        case .water: return SKColor(red: 0.10, green: 0.22, blue: 0.40, alpha: 1)
        case .wall: return SKColor(red: 0.33, green: 0.30, blue: 0.27, alpha: 1)
        }
    }

    private func fogAlpha(_ fog: FogVisibility) -> CGFloat {
        switch fog {
        case .visible: return 0.0
        case .explored: return 0.42
        case .hidden: return 0.86
        }
    }

    private func ownerColor(_ ownerID: PlayerID, isBuilding: Bool) -> SKColor {
        let colors: [SKColor] = [
            SKColor(red: 0.30, green: 0.58, blue: 0.95, alpha: 1),
            SKColor(red: 0.92, green: 0.35, blue: 0.30, alpha: 1),
            SKColor(red: 0.35, green: 0.80, blue: 0.45, alpha: 1),
            SKColor(red: 0.88, green: 0.72, blue: 0.28, alpha: 1)
        ]
        let base = colors[Int(ownerID) % colors.count]
        return isBuilding ? base.withAlphaComponent(0.78) : base
    }

    private func animationColor(_ kind: AnimationKind) -> SKColor {
        switch kind {
        case .explosion: return .orange
        case .attackFlash: return .red
        case .moveMarker: return .cyan
        case .spawn, .buildProgress: return .green
        case .abilityEffect, .alertRing: return .purple
        case .selectionPulse: return .white
        }
    }
}

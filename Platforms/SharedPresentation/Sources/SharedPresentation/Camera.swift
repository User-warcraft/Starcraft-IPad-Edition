import Foundation
import SharedCore

/// 屏幕坐标（SwiftUI / SpriteKit 通用，避免表现层依赖 CoreGraphics）。
public struct ScreenPoint: Codable, Equatable, Sendable {
    public let x: Double
    public let y: Double

    public init(x: Double, y: Double) {
        self.x = x
        self.y = y
    }

    public var magnitude: Double { (x * x + y * y).squareRoot() }

    public func offset(dx: Double, dy: Double) -> ScreenPoint {
        ScreenPoint(x: x + dx, y: y + dy)
    }
}

public struct ScreenRect: Codable, Equatable, Sendable {
    public let minX: Double
    public let minY: Double
    public let maxX: Double
    public let maxY: Double

    public init(minX: Double, minY: Double, maxX: Double, maxY: Double) {
        self.minX = min(minX, maxX)
        self.minY = min(minY, maxY)
        self.maxX = max(minX, maxX)
        self.maxY = max(minY, maxY)
    }

    public static func between(_ a: ScreenPoint, _ b: ScreenPoint) -> ScreenRect {
        ScreenRect(minX: a.x, minY: a.y, maxX: b.x, maxY: b.y)
    }

    public var width: Double { maxX - minX }
    public var height: Double { maxY - minY }

    public func contains(_ p: ScreenPoint) -> Bool {
        p.x >= minX && p.x <= maxX && p.y >= minY && p.y <= maxY
    }
}

/// 地图视口矩形（地图格坐标，原点在左上角，x 向右，y 向下）。
public struct MapRect: Codable, Equatable, Sendable {
    public let minX: Double
    public let minY: Double
    public let maxX: Double
    public let maxY: Double

    public var width: Double { maxX - minX }
    public var height: Double { maxY - minY }

    public func contains(_ p: GridPosition) -> Bool {
        let cx = Double(p.x) + 0.5
        let cy = Double(p.y) + 0.5
        return cx >= minX && cx <= maxX && cy >= minY && cy <= maxY
    }
}

/// 相机状态：以地图格中心为坐标单位，(centerX, centerY) 为视口中心。
/// 缩放 zoom 表示每格在屏幕上的像素比例系数：tileScreenSize = baseTileSize * zoom。
public struct CameraState: Codable, Equatable, Sendable {
    public static let baseTileSize: Double = 32.0
    public static let minZoom: Double = 0.5
    public static let maxZoom: Double = 2.5

    public var centerX: Double
    public var centerY: Double
    public var zoom: Double
    /// 视口尺寸（屏幕点）。
    public var viewportWidth: Double
    public var viewportHeight: Double

    public init(centerX: Double, centerY: Double,
                zoom: Double = 1.0,
                viewportWidth: Double = 1024.0,
                viewportHeight: Double = 768.0) {
        self.centerX = centerX
        self.centerY = centerY
        self.zoom = Self.clampZoom(zoom)
        self.viewportWidth = max(1.0, viewportWidth)
        self.viewportHeight = max(1.0, viewportHeight)
    }

    public static func clampZoom(_ value: Double) -> Double {
        guard value.isFinite else { return 1.0 }
        return min(maxZoom, max(minZoom, value))
    }

    public var tileScreenSize: Double { Self.baseTileSize * zoom }

    /// 将相机中心约束在地图范围内，避免视野大面积移出地图。
    public mutating func clamp(mapWidth: Int, mapHeight: Int) {
        let w = Double(max(1, mapWidth))
        let h = Double(max(1, mapHeight))
        let halfViewW = viewportWidth / (2.0 * tileScreenSize)
        let halfViewH = viewportHeight / (2.0 * tileScreenSize)
        if halfViewW * 2 >= w {
            centerX = w / 2.0
        } else {
            centerX = min(max(centerX, halfViewW), w - halfViewW)
        }
        if halfViewH * 2 >= h {
            centerY = h / 2.0
        } else {
            centerY = min(max(centerY, halfViewH), h - halfViewH)
        }
    }

    /// 屏幕点 → 地图格坐标。
    public func grid(at screen: ScreenPoint) -> GridPosition {
        let mapX = centerX + (screen.x - viewportWidth / 2.0) / tileScreenSize
        let mapY = centerY + (screen.y - viewportHeight / 2.0) / tileScreenSize
        return GridPosition(x: Int(floor(mapX)), y: Int(floor(mapY)))
    }

    /// 地图格坐标 → 屏幕点（格中心）。
    public func screen(for position: GridPosition) -> ScreenPoint {
        let dx = (Double(position.x) + 0.5 - centerX) * tileScreenSize
        let dy = (Double(position.y) + 0.5 - centerY) * tileScreenSize
        return ScreenPoint(x: viewportWidth / 2.0 + dx,
                           y: viewportHeight / 2.0 + dy)
    }

    /// 屏幕位移 → 地图中心位移（拖动画布时方向取反）。
    public mutating func pan(screenDX: Double, screenDY: Double,
                             mapWidth: Int, mapHeight: Int) {
        centerX -= screenDX / tileScreenSize
        centerY -= screenDY / tileScreenSize
        clamp(mapWidth: mapWidth, mapHeight: mapHeight)
    }

    /// 以屏幕锚点为中心缩放，保持锚点下的地图格不动。
    public mutating func zoom(by factor: Double, anchor: ScreenPoint? = nil,
                              mapWidth: Int, mapHeight: Int) {
        let oldZoom = zoom
        let newZoom = Self.clampZoom(oldZoom * factor)
        guard newZoom != oldZoom else { return }
        let pin = anchor ?? ScreenPoint(x: viewportWidth / 2.0, y: viewportHeight / 2.0)
        // 锚点下的连续地图坐标（不取整，避免亚格误差累积）。
        let mapBeforeX = centerX + (pin.x - viewportWidth / 2.0) / (Self.baseTileSize * oldZoom)
        let mapBeforeY = centerY + (pin.y - viewportHeight / 2.0) / (Self.baseTileSize * oldZoom)
        zoom = newZoom
        centerX = mapBeforeX - (pin.x - viewportWidth / 2.0) / tileScreenSize
        centerY = mapBeforeY - (pin.y - viewportHeight / 2.0) / tileScreenSize
        clamp(mapWidth: mapWidth, mapHeight: mapHeight)
    }

    public mutating func center(on position: GridPosition,
                                mapWidth: Int, mapHeight: Int) {
        centerX = Double(position.x) + 0.5
        centerY = Double(position.y) + 0.5
        clamp(mapWidth: mapWidth, mapHeight: mapHeight)
    }

    /// 当前可见地图范围（用于剔除屏幕外格子/实体）。
    public var visibleMapRect: MapRect {
        MapRect(minX: centerX - viewportWidth / (2.0 * tileScreenSize),
                minY: centerY - viewportHeight / (2.0 * tileScreenSize),
                maxX: centerX + viewportWidth / (2.0 * tileScreenSize),
                maxY: centerY + viewportHeight / (2.0 * tileScreenSize))
    }

    /// 在给定地图上取整后的可见格范围。
    public func visibleCellBounds(mapWidth: Int, mapHeight: Int) ->
        (minX: Int, minY: Int, maxX: Int, maxY: Int) {
        let r = visibleMapRect
        return (min(max(0, Int(floor(r.minX))), max(0, mapWidth - 1)),
                min(max(0, Int(floor(r.minY))), max(0, mapHeight - 1)),
                min(max(0, Int(ceil(r.maxX))), max(0, mapWidth - 1)),
                min(max(0, Int(ceil(r.maxY))), max(0, mapHeight - 1)))
    }
}

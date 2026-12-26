import Foundation

/// 世界坐标（连续）。用于网格坐标与渲染/移动坐标的转换。
/// 使用 Double 仅在单个平台内做确定性比较（Phase 2 测试均在 Windows 同一工具链）。
public struct WorldPosition: Codable, Equatable, Sendable {
    public let x: Double
    public let y: Double

    public init(x: Double, y: Double) {
        self.x = x
        self.y = y
    }
}

/// 网格地图：宽、高 + 一维行优先（row-major）地形数组。
/// 索引 = y * width + x。数组结构便于确定性序列化与避免每 tick 重建。
public struct GridMap: Codable, Equatable, Sendable {
    public let width: Int
    public let height: Int
    /// 一格对应的世界单位长度（坐标转换比例）。
    public let tileWorldSize: Double
    /// 当前地形，行优先。
    public internal(set) var cells: [TerrainType]
    /// 加载时的初始快照，供 reset 恢复（不参与编码，解码后由 cells 派生）。
    private let initialCells: [TerrainType]

    private enum CodingKeys: String, CodingKey {
        case width, height, tileWorldSize, cells
    }

    /// 用统一初始地形创建空地图。
    public init(width: Int, height: Int, tileWorldSize: Double = 1.0, defaultTerrain: TerrainType = .plain) {
        self.width = width
        self.height = height
        self.tileWorldSize = tileWorldSize
        self.cells = Array(repeating: defaultTerrain, count: max(0, width * height))
        self.initialCells = self.cells
    }

    /// 用显式地形数组创建地图（供加载器使用），并做结构校验。
    public init(width: Int, height: Int, tileWorldSize: Double = 1.0, cells: [TerrainType]) throws {
        guard width > 0 else { throw MapError.invalidSize(width, height) }
        guard height > 0 else { throw MapError.invalidSize(width, height) }
        guard cells.count == width * height else {
            throw MapError.cellCountMismatch(expected: width * height, actual: cells.count)
        }
        guard tileWorldSize.isFinite, tileWorldSize > 0 else {
            throw MapError.invalidTileWorldSize(tileWorldSize)
        }
        self.width = width
        self.height = height
        self.tileWorldSize = tileWorldSize
        self.cells = cells
        self.initialCells = cells
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let w = try c.decode(Int.self, forKey: .width)
        let h = try c.decode(Int.self, forKey: .height)
        let s = try c.decode(Double.self, forKey: .tileWorldSize)
        let cs = try c.decode([TerrainType].self, forKey: .cells)
        try self.init(width: w, height: h, tileWorldSize: s, cells: cs)
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(width, forKey: .width)
        try c.encode(height, forKey: .height)
        try c.encode(tileWorldSize, forKey: .tileWorldSize)
        try c.encode(cells, forKey: .cells)
    }

    // MARK: - 索引与边界

    /// 一维数组索引；坐标越界返回 nil。
    public func index(x: Int, y: Int) -> Int? {
        guard x >= 0, x < width, y >= 0, y < height else { return nil }
        return y * width + x
    }

    public func isInBounds(_ p: GridPosition) -> Bool {
        return index(x: p.x, y: p.y) != nil
    }

    // MARK: - 地形查询与修改

    public func terrain(at p: GridPosition) -> TerrainType? {
        guard let i = index(x: p.x, y: p.y) else { return nil }
        return cells[i]
    }

    /// 坐标在界内且地形可通行才返回 true。
    public func isPassable(_ p: GridPosition) -> Bool {
        guard let t = terrain(at: p) else { return false }
        return t.isPassable
    }

    @discardableResult
    public mutating func setTerrain(_ terrain: TerrainType, at p: GridPosition) -> Bool {
        guard let i = index(x: p.x, y: p.y) else { return false }
        cells[i] = terrain
        return true
    }

    /// 恢复到加载时的初始地形布局。不清空、不重建结构，只复原 cells 值。
    public mutating func reset() {
        cells = initialCells
    }

    // MARK: - 坐标转换

    /// 网格坐标 → 世界坐标（格中心）。
    public func gridToWorld(_ p: GridPosition) -> WorldPosition {
        return WorldPosition(
            x: (Double(p.x) + 0.5) * tileWorldSize,
            y: (Double(p.y) + 0.5) * tileWorldSize
        )
    }

    /// 世界坐标 → 网格坐标（向下取整）；越界仍返回计算值，由调用方检查边界。
    public func worldToGrid(_ p: WorldPosition) -> GridPosition {
        return GridPosition(
            x: Int(floor(p.x / tileWorldSize)),
            y: Int(floor(p.y / tileWorldSize))
        )
    }
}

public enum MapError: Error, Equatable, CustomStringConvertible {
    case invalidSize(Int, Int)
    case cellCountMismatch(expected: Int, actual: Int)
    case invalidTileWorldSize(Double)
    case outOfBounds(GridPosition)

    public var description: String {
        switch self {
        case .invalidSize(let w, let h):
            return "地图尺寸必须为正，实际为 \(w)x\(h)"
        case .cellCountMismatch(let expected, let actual):
            return "地形格数不匹配：期望 \(expected)，实际 \(actual)"
        case .invalidTileWorldSize(let s):
            return "tileWorldSize 必须为正有限数，实际为 \(s)"
        case .outOfBounds(let p):
            return "坐标越界: (\(p.x), \(p.y))"
        }
    }
}

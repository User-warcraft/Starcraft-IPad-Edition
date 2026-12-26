import Foundation

/// 复杂寻路器（Phase 4）：确定性 A* 实现。
/// - 8 邻域移动，正交代价 1.0、对角代价 √2，禁止切角。
/// - 高地地形额外代价 1.25（引导单位优先走平地/坡道）。
/// - 支持动态障碍回调与逐边通行判定（悬崖/坡道/占格）。
/// - 堆内比较使用 (f, h, nodeIndex) 三级字典序，保证相同输入完全一致的路径。
public enum AStarPathfinder: PathFinding {
    public struct Neighbor: Equatable, Sendable {
        public let dx: Int
        public let dy: Int
        public let cost: Double
    }

    /// 固定顺序的 8 邻域：上、右、下、左、右上、右下、左下、左上。
    public static let directions: [Neighbor] = [
        Neighbor(dx: 0, dy: -1, cost: 1.0),
        Neighbor(dx: 1, dy: 0, cost: 1.0),
        Neighbor(dx: 0, dy: 1, cost: 1.0),
        Neighbor(dx: -1, dy: 0, cost: 1.0),
        Neighbor(dx: 1, dy: -1, cost: 1.4142135623730951),
        Neighbor(dx: 1, dy: 1, cost: 1.4142135623730951),
        Neighbor(dx: -1, dy: 1, cost: 1.4142135623730951),
        Neighbor(dx: -1, dy: -1, cost: 1.4142135623730951)
    ]

    /// PathFinding 协议入口（仅按地形与可选 passable 判定）。
    public static func findPath(
        from: GridPosition,
        to: GridPosition,
        in map: GridMap,
        passable: ((GridPosition) -> Bool)? = nil
    ) -> PathResult {
        return findPath(
            from: from, to: to, in: map,
            passable: passable,
            canStep: nil,
            terrainCost: { $0 == .highGround ? 1.25 : 1.0 }
        )
    }

    /// 完整入口：支持悬崖/坡道逐边规则与自定义地形代价。
    public static func findPath(
        from: GridPosition,
        to: GridPosition,
        in map: GridMap,
        passable: ((GridPosition) -> Bool)? = nil,
        canStep: ((GridPosition, GridPosition) -> Bool)? = nil,
        terrainCost: ((TerrainType) -> Double)? = nil,
        ignoreTerrainPassability: Bool = false
    ) -> PathResult {
        func isOpen(_ p: GridPosition) -> Bool {
            guard map.isInBounds(p) else { return false }
            if !ignoreTerrainPassability, !map.isPassable(p) { return false }
            return passable?(p) ?? true
        }
        func stepAllowed(_ a: GridPosition, _ b: GridPosition) -> Bool {
            guard isOpen(b) else { return false }
            return canStep?(a, b) ?? true
        }
        guard isOpen(from) else { return .invalidStart }
        guard isOpen(to) else { return .invalidGoal }
        if from == to { return .path([from]) }

        let total = map.width * map.height
        let startIndex = from.y * map.width + from.x
        let goalIndex = to.y * map.width + to.x
        var gScore = Array(repeating: Double.infinity, count: total)
        var parent = Array(repeating: -1, count: total)
        var closed = Array(repeating: false, count: total)
        gScore[startIndex] = 0.0

        var heap = BinaryHeap()
        heap.push(Node(index: startIndex, f: heuristic(from, to), h: heuristic(from, to)))

        while let current = heap.pop() {
            if closed[current.index] { continue }
            closed[current.index] = true
            if current.index == goalIndex { break }

            let cx = current.index % map.width
            let cy = current.index / map.width
            let currentPos = GridPosition(x: cx, y: cy)

            for dir in directions {
                let nx = cx + dir.dx
                let ny = cy + dir.dy
                guard map.isInBounds(GridPosition(x: nx, y: ny)) else { continue }
                let ni = ny * map.width + nx
                if closed[ni] { continue }
                let nextPos = GridPosition(x: nx, y: ny)
                guard stepAllowed(currentPos, nextPos) else { continue }
                // 禁止对角切角：两个相邻正交格都必须可通行。
                if dir.dx != 0 && dir.dy != 0 {
                    guard isOpen(GridPosition(x: cx + dir.dx, y: cy)),
                          isOpen(GridPosition(x: cx, y: cy + dir.dy)) else { continue }
                }
                let multiplier = terrainCost?(map.cells[ni]) ?? 1.0
                let tentative = gScore[current.index] + dir.cost * multiplier
                guard tentative < gScore[ni] else { continue }
                gScore[ni] = tentative
                parent[ni] = current.index
                let h = heuristic(nextPos, to)
                heap.push(Node(index: ni, f: tentative + h, h: h))
            }
        }

        guard parent[goalIndex] != -1 else { return .noPath }
        var reversed: [GridPosition] = []
        var cursor = goalIndex
        while true {
            reversed.append(GridPosition(x: cursor % map.width, y: cursor / map.width))
            if cursor == startIndex { break }
            cursor = parent[cursor]
        }
        return .path(reversed.reversed())
    }

    /// 八方向距离启发式（可采纳：对角线代价 √2，正交 1.0）。
    private static func heuristic(_ a: GridPosition, _ b: GridPosition) -> Double {
        let dx = Double(abs(a.x - b.x))
        let dy = Double(abs(a.y - b.y))
        let diagonal = min(dx, dy)
        return diagonal * 1.4142135623730951 + (dx + dy - 2 * diagonal)
    }

    private struct Node: Equatable, Sendable {
        let index: Int
        let f: Double
        let h: Double
    }

    /// 确定性最小堆：比较 (f, h, index)，相同值按字典序稳定。
    private struct BinaryHeap {
        private var items: [Node] = []

        var isEmpty: Bool { items.isEmpty }

        mutating func push(_ node: Node) {
            items.append(node)
            var i = items.count - 1
            while i > 0 {
                let p = (i - 1) / 2
                if precedes(items[i], items[p]) {
                    items.swapAt(i, p)
                    i = p
                } else { break }
            }
        }

        mutating func pop() -> Node? {
            guard !items.isEmpty else { return nil }
            let top = items[0]
            let last = items.removeLast()
            if !items.isEmpty {
                items[0] = last
                var i = 0
                while true {
                    let l = 2 * i + 1
                    let r = l + 1
                    var best = i
                    if l < items.count && precedes(items[l], items[best]) { best = l }
                    if r < items.count && precedes(items[r], items[best]) { best = r }
                    if best == i { break }
                    items.swapAt(i, best)
                    i = best
                }
            }
            return top
        }

        private func precedes(_ a: Node, _ b: Node) -> Bool {
            if a.f != b.f { return a.f < b.f }
            if a.h != b.h { return a.h < b.h }
            return a.index < b.index
        }
    }
}

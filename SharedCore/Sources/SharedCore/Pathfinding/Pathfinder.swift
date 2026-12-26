import Foundation

/// 寻路结果。明确区分成功与各类失败，便于上层处理与测试。
public enum PathResult: Equatable, Sendable {
    /// 完整路径，含起点与终点。
    case path([GridPosition])
    /// 存在地图但无可达路径。
    case noPath
    /// 起点越界或不可通行。
    case invalidStart
    /// 终点越界或不可通行。
    case invalidGoal

    public var positions: [GridPosition]? {
        if case .path(let p) = self { return p }
        return nil
    }

    public var isSuccess: Bool {
        if case .path = self { return true }
        return false
    }
}

/// 寻路器抽象。Phase 2 提供 BFS 实现，未来可替换为 A* 而不改变调用方。
public protocol PathFinding {
    /// 在给定地图上寻找从 from 到 to 的路径。
    /// - parameter passable: 额外通行判定（如动态单位占位），默认只按地形。
    static func findPath(
        from: GridPosition,
        to: GridPosition,
        in map: GridMap,
        passable: ((GridPosition) -> Bool)?
    ) -> PathResult
}

/// 基础网格 BFS 寻路：4 邻域，保证最短路径（按步数），确定性遍历顺序。
/// 复杂度 O(width*height)，不追求过早优化。
public enum GridPathfinder: PathFinding {
    /// 4 邻域方向，固定顺序保证确定性。
    private static let directions: [(dx: Int, dy: Int)] = [
        (0, -1), (1, 0), (0, 1), (-1, 0)   // 上、右、下、左
    ]

    public static func findPath(
        from: GridPosition,
        to: GridPosition,
        in map: GridMap,
        passable: ((GridPosition) -> Bool)? = nil
    ) -> PathResult {
        func isOpen(_ p: GridPosition) -> Bool {
            guard map.isInBounds(p), map.isPassable(p) else { return false }
            return passable?(p) ?? true
        }

        guard isOpen(from) else { return .invalidStart }
        guard isOpen(to) else { return .invalidGoal }
        if from == to { return .path([from]) }

        let total = map.width * map.height
        // parent[index] = 前驱索引；-1 表示未访问。
        var parent = Array(repeating: -1, count: total)
        let startIndex = from.y * map.width + from.x
        let goalIndex = to.y * map.width + to.x
        parent[startIndex] = startIndex

        // 用数组实现队列 + 头指针，避免 removeFirst 的 O(n) 复制。
        var queue: [Int] = []
        queue.reserveCapacity(total)
        queue.append(startIndex)
        var head = 0

        while head < queue.count {
            let current = queue[head]
            head += 1
            if current == goalIndex { break }
            let cx = current % map.width
            let cy = current / map.width
            for dir in directions {
                let nx = cx + dir.dx
                let ny = cy + dir.dy
                guard map.isInBounds(GridPosition(x: nx, y: ny)) else { continue }
                let ni = ny * map.width + nx
                guard parent[ni] == -1 else { continue }   // 已访问
                let neighbor = GridPosition(x: nx, y: ny)
                guard isOpen(neighbor) else { continue }
                parent[ni] = current
                queue.append(ni)
            }
        }

        guard parent[goalIndex] != -1 else { return .noPath }

        // 回溯：从终点沿 parent 回到起点，再反转。
        var reversed: [GridPosition] = []
        var cursor = goalIndex
        while true {
            let x = cursor % map.width
            let y = cursor / map.width
            reversed.append(GridPosition(x: x, y: y))
            if cursor == startIndex { break }
            cursor = parent[cursor]
        }
        return .path(reversed.reversed())
    }
}

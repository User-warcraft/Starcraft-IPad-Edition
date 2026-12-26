import XCTest
@testable import SharedCore

final class PathfindingTests: XCTestCase {
    private func openMap() throws -> GridMap {
        return try GridMap(width: 8, height: 8, cells: Array(repeating: .plain, count: 64))
    }

    func testStraightPath() throws {
        let map = try openMap()
        let result = GridPathfinder.findPath(from: GridPosition(x: 1, y: 1),
                                             to: GridPosition(x: 4, y: 1), in: map)
        guard case .path(let p) = result else { return XCTFail("expected path, got \(result)") }
        XCTAssertEqual(p.first, GridPosition(x: 1, y: 1))
        XCTAssertEqual(p.last, GridPosition(x: 4, y: 1))
        XCTAssertEqual(p.count, 4, "BFS 应给出最短（3 步）路径")
    }

    func testSameCellPath() throws {
        let map = try openMap()
        let result = GridPathfinder.findPath(from: GridPosition(x: 2, y: 2),
                                             to: GridPosition(x: 2, y: 2), in: map)
        XCTAssertEqual(result, .path([GridPosition(x: 2, y: 2)]))
    }

    func testObstacleDetour() throws {
        var map = try openMap()
        // 在第 1 行竖起一道墙，只留底部绕行
        for x in 1...5 {
            map.setTerrain(.wall, at: GridPosition(x: x, y: 2))
        }
        let result = GridPathfinder.findPath(from: GridPosition(x: 3, y: 1),
                                             to: GridPosition(x: 3, y: 3), in: map)
        guard case .path(let p) = result else { return XCTFail("expected detour path") }
        // 路径不得经过墙格
        for cell in p {
            XCTAssertTrue(map.isPassable(cell), "路径经过不可通行格 \(cell)")
        }
        XCTAssertEqual(p.last, GridPosition(x: 3, y: 3))
        XCTAssertTrue(p.count > 3, "绕行路径应长于直线")
    }

    func testNoPathWhenWalledOff() throws {
        var map = try openMap()
        // 用墙完全包围起点
        map.setTerrain(.wall, at: GridPosition(x: 2, y: 1))
        map.setTerrain(.wall, at: GridPosition(x: 0, y: 1))
        map.setTerrain(.wall, at: GridPosition(x: 1, y: 0))
        map.setTerrain(.wall, at: GridPosition(x: 1, y: 2))
        let result = GridPathfinder.findPath(from: GridPosition(x: 1, y: 1),
                                             to: GridPosition(x: 6, y: 6), in: map)
        XCTAssertEqual(result, .noPath)
    }

    func testInvalidStartAndGoal() throws {
        var map = try openMap()
        map.setTerrain(.water, at: GridPosition(x: 0, y: 0))
        let r1 = GridPathfinder.findPath(from: GridPosition(x: 0, y: 0),
                                         to: GridPosition(x: 3, y: 3), in: map)
        XCTAssertEqual(r1, .invalidStart)
        let r2 = GridPathfinder.findPath(from: GridPosition(x: 1, y: 1),
                                         to: GridPosition(x: 99, y: 99), in: map)
        XCTAssertEqual(r2, .invalidGoal)
    }

    func testDeterministicPath() throws {
        let map = try openMap()
        let a = GridPathfinder.findPath(from: GridPosition(x: 0, y: 7),
                                        to: GridPosition(x: 7, y: 0), in: map)
        let b = GridPathfinder.findPath(from: GridPosition(x: 0, y: 7),
                                        to: GridPosition(x: 7, y: 0), in: map)
        XCTAssertEqual(a, b, "相同地图与端点必须产生相同路径")
    }

    func testCustomPassableClosure() throws {
        let map = try openMap()
        // 额外禁止经过某格（模拟动态占位）
        let blocked = GridPosition(x: 2, y: 2)
        let result = GridPathfinder.findPath(from: GridPosition(x: 1, y: 2),
                                             to: GridPosition(x: 3, y: 2), in: map,
                                             passable: { $0 != blocked })
        guard case .path(let p) = result else { return XCTFail("expected path") }
        XCTAssertFalse(p.contains(blocked), "自定义不可通行格不得出现在路径中")
    }
}

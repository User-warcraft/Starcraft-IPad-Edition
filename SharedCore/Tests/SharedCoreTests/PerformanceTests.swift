import XCTest
@testable import SharedCore

/// Phase 2 基础性能数据（非严格基准，记录量级）。
/// 目的：验证地图不在每 tick 重建、占格查询成本可控、无每 tick 全量数组复制。
final class PerformanceTests: XCTestCase {
    func testMapCreationAndResetPerformance() throws {
        // 128x128 地图：初始化 + 100 次 reset。reset 只复原 cells，不重建结构。
        let w = 128, h = 128
        let cells = Array(repeating: TerrainType.plain, count: w * h)
        let map = try GridMap(width: w, height: h, cells: cells)

        var mutable = map
        let t0 = Date()
        for i in 0..<100 {
            mutable.setTerrain(.wall, at: GridPosition(x: i % w, y: i / w))
            mutable.reset()
        }
        let elapsed = Date().timeIntervalSince(t0)
        print("[PERF] map 128x128: 100x(setTerrain+reset) = \(String(format: "%.4f", elapsed))s")
        XCTAssertEqual(mutable, map, "reset 必须复原")
        XCTAssertLessThan(elapsed, 5.0, "100 次 reset 不应超过 5 秒")
    }

    func testOccupancyQueryWithManyPlacements() throws {
        // 200 个建筑占位 + 500 次碰撞查询。
        let map = try GridMap(width: 64, height: 64, cells: Array(repeating: .plain, count: 64 * 64))
        var placements: [EntityPlacement] = []
        for i in 0..<200 {
            let p = EntityPlacement(entityID: EntityID(i + 1),
                                    origin: GridPosition(x: (i * 7) % 60, y: (i * 13) % 60),
                                    footprint: Footprint(width: 2, height: 2))
            placements.append(p)
        }
        let t0 = Date()
        var collisions = 0
        for i in 0..<500 {
            let p = EntityPlacement(entityID: EntityID(1000 + i),
                                    origin: GridPosition(x: i % 60, y: (i * 3) % 60),
                                    footprint: .unit)
            if SpatialSystem.collides(p, with: placements, in: map) { collisions += 1 }
        }
        let elapsed = Date().timeIntervalSince(t0)
        print("[PERF] occupancy: 500 queries over 200 placements = \(String(format: "%.4f", elapsed))s (collisions=\(collisions))")
        XCTAssertLessThan(elapsed, 10.0, "500 次查询不应超过 10 秒")
    }

    func testSimulationTickWithManyMovingUnits() throws {
        // 100 个单位同时移动，推进 200 tick。验证无异常退化。
        let map = try GridMap(width: 40, height: 40, cells: Array(repeating: .plain, count: 40 * 40))
        var state = GameState(players: [Player(id: 0, name: "P")], map: map)
        for i in 0..<100 {
            let x = i % 30
            let y = i / 30
            let id = state.addEntity(typeKey: "unit", ownerID: 0, position: GridPosition(x: x, y: y))
            _ = MovementSystem.issueMove(entityID: id, from: GridPosition(x: x, y: y),
                                         to: GridPosition(x: x + 5, y: y), speed: 1.0, in: &state)
        }
        let sim = Simulation(config: GameConfiguration(tickHz: 30, mapWidth: 40, mapHeight: 40),
                             initialState: state)
        let t0 = Date()
        sim.advance(ticks: 200)
        let elapsed = Date().timeIntervalSince(t0)
        print("[PERF] simulation: 100 units x 200 ticks = \(String(format: "%.4f", elapsed))s")
        XCTAssertEqual(sim.state.tick, 200)
        XCTAssertLessThan(elapsed, 10.0, "100 单位 200 tick 不应超过 10 秒")
    }

    func testPathfindingOnLargeMap() throws {
        let map = try GridMap(width: 60, height: 60, cells: Array(repeating: .plain, count: 60 * 60))
        let t0 = Date()
        let result = GridPathfinder.findPath(from: GridPosition(x: 0, y: 0),
                                             to: GridPosition(x: 59, y: 59), in: map)
        let elapsed = Date().timeIntervalSince(t0)
        print("[PERF] pathfinding 60x60 corner-to-corner = \(String(format: "%.4f", elapsed))s")
        XCTAssertTrue(result.isSuccess)
        XCTAssertLessThan(elapsed, 3.0, "单次 BFS 不应超过 3 秒")
    }
}

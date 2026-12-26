import XCTest
@testable import SharedCore

final class MovementTests: XCTestCase {
    /// 构造一个 10x10 全平地地图 + 一个在 (1,1) 的单位，并下发到 (5,1) 的移动命令。
    private func makeMovingState(speed: Double = 1.0) throws -> GameState {
        let map = try GridMap(width: 10, height: 10, cells: Array(repeating: .plain, count: 100))
        var state = GameState(players: [Player(id: 0, name: "P1")], map: map)
        state.addEntity(typeKey: "unit", ownerID: 0, position: GridPosition(x: 1, y: 1))
        let r = MovementSystem.issueMove(entityID: 1, from: GridPosition(x: 1, y: 1),
                                         to: GridPosition(x: 5, y: 1), speed: speed, in: &state)
        XCTAssertTrue(r.isSuccess, "移动命令应成功")
        return state
    }

    func testIssueMoveCreatesPath() throws {
        var state = GameState(
            players: [Player(id: 0, name: "P1")],
            map: try GridMap(width: 10, height: 10, cells: Array(repeating: .plain, count: 100)))
        state.addEntity(typeKey: "unit", ownerID: 0, position: GridPosition(x: 1, y: 1))
        let r = MovementSystem.issueMove(entityID: 1, from: GridPosition(x: 1, y: 1),
                                         to: GridPosition(x: 5, y: 1), speed: 1.0, in: &state)
        guard case .issued(let path) = r else { return XCTFail("expected issued, got \(r)") }
        XCTAssertEqual(path.first, GridPosition(x: 1, y: 1))
        XCTAssertEqual(path.last, GridPosition(x: 5, y: 1))
        XCTAssertEqual(state.movements[1]?.status, .moving)
        XCTAssertEqual(state.movements[1]?.current, GridPosition(x: 1, y: 1))
        XCTAssertEqual(state.movements[1]?.path.first, GridPosition(x: 2, y: 1))
    }

    func testMoveAdvancesByTick() throws {
        var state = try makeMovingState()
        // speed=1.0 格/tick：每推进 1 tick 前进 1 格，沿直线 x 递增
        MovementSystem.advanceOneTick(in: &state)
        XCTAssertEqual(state.entity(withID: 1)?.position, GridPosition(x: 2, y: 1))
        MovementSystem.advanceOneTick(in: &state)
        XCTAssertEqual(state.entity(withID: 1)?.position, GridPosition(x: 3, y: 1))
        XCTAssertEqual(state.movements[1]?.status, .moving)
    }

    func testMoveArrivesAndStops() throws {
        var state = try makeMovingState()
        for _ in 0..<10 { MovementSystem.advanceOneTick(in: &state) }
        XCTAssertEqual(state.entity(withID: 1)?.position, GridPosition(x: 5, y: 1))
        XCTAssertEqual(state.movements[1]?.status, .arrived)
        // 到达后继续推进不再改变位置
        for _ in 0..<5 { MovementSystem.advanceOneTick(in: &state) }
        XCTAssertEqual(state.entity(withID: 1)?.position, GridPosition(x: 5, y: 1))
    }

    func testFasterSpeedCrossesMultipleCells() throws {
        var state = try makeMovingState(speed: 2.5)
        MovementSystem.advanceOneTick(in: &state)
        // 2.5 格/tick：前进 2 格，余 0.5 进度
        XCTAssertEqual(state.entity(withID: 1)?.position, GridPosition(x: 3, y: 1))
        XCTAssertEqual(state.movements[1]!.progress, 0.5, accuracy: 1e-9)
        MovementSystem.advanceOneTick(in: &state)
        // 再前进 2 格到 (5,1) 到达，余 0.5 被清零
        XCTAssertEqual(state.entity(withID: 1)?.position, GridPosition(x: 5, y: 1))
        XCTAssertEqual(state.movements[1]?.status, .arrived)
    }

    func testOccupancyBlocksMovement() throws {
        let map = try GridMap(width: 10, height: 10, cells: Array(repeating: .plain, count: 100))
        var state = GameState(players: [Player(id: 0, name: "P")], map: map)
        state.addEntity(typeKey: "u", ownerID: 0, position: GridPosition(x: 0, y: 0))
        _ = MovementSystem.issueMove(entityID: 1, from: GridPosition(x: 0, y: 0),
                                     to: GridPosition(x: 3, y: 0), speed: 1.0, in: &state)
        // 建筑占位挡在 (1,0)
        let building = EntityPlacement(entityID: 99, origin: GridPosition(x: 1, y: 0),
                                       footprint: .unit)
        MovementSystem.advanceOneTick(in: &state, occupancies: [building])
        XCTAssertEqual(state.entity(withID: 1)?.position, GridPosition(x: 0, y: 0))
        XCTAssertEqual(state.movements[1]?.status, .blocked)
    }

    func testWallBlocksMovement() throws {
        var map = try GridMap(width: 10, height: 10, cells: Array(repeating: .plain, count: 100))
        // 目标方向与起点相邻处设墙，寻路会绕行而非穿过
        map.setTerrain(.wall, at: GridPosition(x: 3, y: 1))
        var state = GameState(players: [Player(id: 0, name: "P")], map: map)
        state.addEntity(typeKey: "u", ownerID: 0, position: GridPosition(x: 1, y: 1))
        _ = MovementSystem.issueMove(entityID: 1, from: GridPosition(x: 1, y: 1),
                                     to: GridPosition(x: 5, y: 1), speed: 1.0, in: &state)
        for _ in 0..<20 { MovementSystem.advanceOneTick(in: &state) }
        // 无论绕行路线如何，单位绝不站在墙格
        XCTAssertNotEqual(state.entity(withID: 1)?.position, GridPosition(x: 3, y: 1))
        XCTAssertEqual(state.entity(withID: 1)?.position, GridPosition(x: 5, y: 1))
    }

    func testInvalidSpeedAndMissingEntity() throws {
        var state = try makeMovingState()
        XCTAssertEqual(MovementSystem.issueMove(entityID: 1, from: GridPosition(x: 1, y: 1),
                                                to: GridPosition(x: 2, y: 1), speed: 0,
                                                in: &state), .invalidSpeed)
        XCTAssertEqual(MovementSystem.issueMove(entityID: 999, from: GridPosition(x: 1, y: 1),
                                                to: GridPosition(x: 2, y: 1), speed: 1,
                                                in: &state), .entityNotFound)
    }

    /// 不同帧率切分（60fps vs 30fps），累计相同时长 → 相同 tick → 相同位置。
    func testFrameRateIndependence() throws {
        func run(frameStep: Double, totalSeconds: Double) throws -> (UInt64, GridPosition?) {
            let state = try makeMovingState(speed: 1.0)
            let config = GameConfiguration(tickHz: 10, mapWidth: 10, mapHeight: 10)
            let sim = Simulation(config: config, initialState: state)
            let frames = Int((totalSeconds / frameStep).rounded())
            for _ in 0..<frames {
                // Simulation.stepOneTick 内部同时驱动 tick 与移动，帧率只影响切分不影响结果
                sim.advance(elapsedSeconds: frameStep)
            }
            let pos = sim.state.entity(withID: 1)?.position
            return (sim.state.tick, pos)
        }
        let a = try run(frameStep: 1.0 / 60.0, totalSeconds: 3.0)
        let b = try run(frameStep: 1.0 / 30.0, totalSeconds: 3.0)
        XCTAssertEqual(a.0, b.0, "相同时长、相同 tickHz 应推进相同 tick 数")
        XCTAssertEqual(a.1, b.1, "不同帧率不得影响模拟位置")
    }
}

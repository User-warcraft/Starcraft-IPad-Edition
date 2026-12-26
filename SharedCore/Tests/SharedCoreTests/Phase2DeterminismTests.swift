import XCTest
@testable import SharedCore

/// Phase 2 确定性专项：对完整 GameState 做 JSON 指纹比较。
/// 覆盖任务书第四节 6 项要求。
final class Phase2DeterminismTests: XCTestCase {
    private func fingerprint(_ state: GameState) throws -> Data {
        return try DeterministicFingerprint.data(of: state)
    }

    private func makeWorld() throws -> (config: GameConfiguration, state: GameState) {
        let map = try GridMap(width: 12, height: 12, cells: Array(repeating: .plain, count: 144))
        var state = GameState(players: [Player(id: 0, name: "P1"), Player(id: 1, name: "P2")], map: map)
        state.economies[0] = PlayerEconomy(playerID: 0, resources: Resources(minerals: 400, gas: 100), supplyCap: 20)
        state.economies[1] = PlayerEconomy(playerID: 1, resources: Resources(minerals: 300, gas: 50), supplyCap: 20)
        let a = state.addEntity(typeKey: "unit", ownerID: 0, position: GridPosition(x: 1, y: 1))
        let b = state.addEntity(typeKey: "unit", ownerID: 1, position: GridPosition(x: 10, y: 10))
        _ = MovementSystem.issueMove(entityID: a, from: GridPosition(x: 1, y: 1),
                                     to: GridPosition(x: 6, y: 1), speed: 1.0, in: &state)
        _ = MovementSystem.issueMove(entityID: b, from: GridPosition(x: 10, y: 10),
                                     to: GridPosition(x: 10, y: 5), speed: 1.0, in: &state)
        return (GameConfiguration(tickHz: 10, mapWidth: 12, mapHeight: 12), state)
    }

    /// 要求1：相同初始地图和输入产生相同结果。
    func testSameMapAndInputSameFingerprint() throws {
        func run() throws -> Data {
            let world = try makeWorld()
            let sim = Simulation(config: world.config, initialState: world.state)
            sim.advance(ticks: 25)
            return try fingerprint(sim.state)
        }
        XCTAssertEqual(try run(), try run())
    }

    /// 要求2：不同渲染帧率不影响模拟结果（相同总时长、相同 tick）。
    func testDifferentFrameRateSameResult() throws {
        func run(frameStep: Double) throws -> Data {
            let world = try makeWorld()
            let sim = Simulation(config: world.config, initialState: world.state)
            let frames = Int((3.0 / frameStep).rounded())
            for _ in 0..<frames { sim.advance(elapsedSeconds: frameStep) }
            return try fingerprint(sim.state)
        }
        XCTAssertEqual(try run(frameStep: 1.0 / 60.0), try run(frameStep: 1.0 / 30.0),
                       "60fps 与 30fps 切分、相同总时长应得到相同状态指纹")
    }

    /// 要求3：单位移动经过相同 tick 后位置一致。
    func testSameTickCountSamePosition() throws {
        func run(ticks: Int) throws -> [EntityID: GridPosition] {
            let world = try makeWorld()
            let sim = Simulation(config: world.config, initialState: world.state)
            sim.advance(ticks: ticks)
            var result: [EntityID: GridPosition] = [:]
            for e in sim.state.entities { result[e.id] = e.position }
            return result
        }
        XCTAssertEqual(try run(ticks: 7), try run(ticks: 7))
    }

    /// 要求4：地图重置后状态恢复（地形布局复原）。
    func testMapResetRestoresState() throws {
        let world = try makeWorld()
        var map = world.state.map!
        let baseline = try fingerprint(world.state)
        map.setTerrain(.wall, at: GridPosition(x: 5, y: 5))
        map.reset()
        var restored = world.state
        restored.map = map
        XCTAssertEqual(try fingerprint(restored), baseline)
    }

    /// 要求5：资源修改顺序确定。
    func testResourceMutationOrderDeterministic() throws {
        func run() throws -> Data {
            let world = try makeWorld()
            var state = world.state
            var e0 = state.economies[0]!
            var e1 = state.economies[1]!
            _ = try? EconomySystem.spend(Resources(minerals: 50, gas: 10), from: &e0)
            _ = EconomySystem.add(Resources(minerals: 25, gas: 5), to: &e1)
            _ = try? EconomySystem.consumeSupply(3, in: &e0)
            state.economies[0] = e0
            state.economies[1] = e1
            return try fingerprint(state)
        }
        XCTAssertEqual(try run(), try run())
    }

    /// 自定义 Codable 往返：encode→decode 必须还原完整状态。
    func testCodableRoundTrip() throws {
        let world = try makeWorld()
        let sim = Simulation(config: world.config, initialState: world.state)
        sim.advance(ticks: 8)
        let data = try JSONEncoder().encode(sim.state)
        let decoded = try JSONDecoder().decode(GameState.self, from: data)
        XCTAssertEqual(decoded, sim.state, "自定义 Codable 往返必须无损")
        // 键还原正确
        XCTAssertEqual(decoded.movements[1]?.entityID, 1)
        XCTAssertEqual(decoded.economies[0]?.playerID, 0)
        XCTAssertEqual(decoded.map?.width, 12)
    }

    /// 要求6：寻路结果可重复。
    func testPathfindingRepeatable() throws {
        var map = try GridMap(width: 20, height: 20, cells: Array(repeating: .plain, count: 400))
        for i in 3...16 { map.setTerrain(.wall, at: GridPosition(x: 10, y: i)) }
        map.setTerrain(.wall, at: GridPosition(x: 10, y: 2))  // 留 (10,1) 和 (10,17) 缺口
        let a = GridPathfinder.findPath(from: GridPosition(x: 2, y: 10), to: GridPosition(x: 18, y: 10), in: map)
        let b = GridPathfinder.findPath(from: GridPosition(x: 2, y: 10), to: GridPosition(x: 18, y: 10), in: map)
        XCTAssertEqual(a, b)
        XCTAssertTrue(a.isSuccess)
    }
}

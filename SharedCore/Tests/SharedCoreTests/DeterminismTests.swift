import XCTest
@testable import SharedCore

final class DeterminismTests: XCTestCase {
    /// 把状态编码为 JSON 数据，作为可跨平台比较的"状态指纹"。
    private func fingerprint(_ state: GameState) throws -> Data {
        return try DeterministicFingerprint.data(of: state)
    }

    private func runSequence(seedTick: UInt64) throws -> Data {
        let config = GameConfiguration(tickHz: 30, mapWidth: 64, mapHeight: 64)
        let players = [Player(id: 0, name: "P1"), Player(id: 1, name: "P2")]
        var initial = GameState(players: players)
        initial.addEntity(typeKey: "test", ownerID: 0, position: GridPosition(x: 1, y: 1))
        initial.tick = seedTick

        let sim = Simulation(config: config, initialState: initial)
        // 固定输入序列：推进 10 tick，暂停，尝试推进（应无效），继续，再推进 5 tick
        sim.advance(ticks: 10)
        sim.pause()
        sim.advance(ticks: 99)
        sim.resume()
        sim.advance(ticks: 5)
        return try fingerprint(sim.state)
    }

    func testSameInputSameResult() throws {
        let a = try runSequence(seedTick: 0)
        let b = try runSequence(seedTick: 0)
        XCTAssertEqual(a, b, "相同初始状态与输入序列必须产生相同状态指纹")
    }

    func testDifferentSeedDifferentResult() throws {
        let a = try runSequence(seedTick: 0)
        let b = try runSequence(seedTick: 1)
        XCTAssertNotEqual(a, b, "不同初始 tick 应产生不同指纹")
    }

    func testResetRestoresDeterministicBaseline() throws {
        let config = GameConfiguration(tickHz: 30, mapWidth: 64, mapHeight: 64)
        let initial = GameState(players: [Player(id: 0, name: "P1")])
        let sim = Simulation(config: config, initialState: initial)
        let baseline = try fingerprint(sim.state)
        sim.advance(ticks: 20)
        sim.reset()
        XCTAssertEqual(try fingerprint(sim.state), baseline)
    }
}

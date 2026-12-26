import XCTest
@testable import SharedCore

final class SimulationTests: XCTestCase {
    private func makeConfig() -> GameConfiguration {
        return GameConfiguration(tickHz: 10, mapWidth: 32, mapHeight: 32)
    }

    private func makeSim() -> Simulation {
        let players = [Player(id: 0, name: "P1")]
        return Simulation(config: makeConfig(), initialState: GameState(players: players))
    }

    func testConfigurationValidation() {
        XCTAssertEqual(makeConfig().tickDuration, 0.1, accuracy: 1e-9)
        XCTAssertThrowsError(try GameConfiguration(tickHz: 0, mapWidth: 8, mapHeight: 8).validate())
        XCTAssertThrowsError(try GameConfiguration(tickHz: 10, mapWidth: 0, mapHeight: 8).validate())
    }

    func testTickAdvanceExplicit() {
        let sim = makeSim()
        let advanced = sim.advance(ticks: 5)
        XCTAssertEqual(advanced, 5)
        XCTAssertEqual(sim.state.tick, 5)
    }

    func testTickAdvanceByElapsedTime() {
        let sim = makeSim()
        // tickHz=10 -> tickDuration=0.1；0.25 秒应推进 2 tick，余 0.05 保留
        let a = sim.advance(elapsedSeconds: 0.25)
        XCTAssertEqual(a, 2)
        XCTAssertEqual(sim.state.tick, 2)
        // 再 0.05 秒，累积达到 0.10，推进 1 tick
        let b = sim.advance(elapsedSeconds: 0.05)
        XCTAssertEqual(b, 1)
        XCTAssertEqual(sim.state.tick, 3)
    }

    func testPauseAndResume() {
        let sim = makeSim()
        XCTAssertFalse(sim.isPaused)
        sim.pause()
        XCTAssertTrue(sim.isPaused)
        XCTAssertEqual(sim.advance(ticks: 5), 0)
        XCTAssertEqual(sim.advance(elapsedSeconds: 1.0), 0)
        XCTAssertEqual(sim.state.tick, 0)
        sim.resume()
        XCTAssertFalse(sim.isPaused)
        XCTAssertEqual(sim.advance(ticks: 3), 3)
        XCTAssertEqual(sim.state.tick, 3)
    }

    func testReset() {
        let sim = makeSim()
        var st = sim.state
        st.addEntity(typeKey: "u", ownerID: 0, position: GridPosition(x: 1, y: 1))
        // reset 恢复的是 init 时的快照（不含后加实体），tick 归零
        sim.advance(ticks: 7)
        XCTAssertEqual(sim.state.tick, 7)
        sim.pause()
        sim.reset()
        XCTAssertEqual(sim.state.tick, 0)
        XCTAssertTrue(sim.state.entities.isEmpty)
        XCTAssertFalse(sim.isPaused)
        XCTAssertEqual(sim.state.nextEntityID, 1)
        _ = st
    }

    func testNegativeElapsedIgnored() {
        let sim = makeSim()
        XCTAssertEqual(sim.advance(elapsedSeconds: -1.0), 0)
        XCTAssertEqual(sim.advance(elapsedSeconds: Double.nan), 0)
        XCTAssertEqual(sim.state.tick, 0)
    }
}

import XCTest
@testable import SharedCore

final class Phase3DeterminismTests: XCTestCase {
    private func runScenario() throws -> GameState {
        let sim = try Phase3TestSupport.makeSimulation(
            minerals: 5000, gas: 5000, supplyCap: 40,
            extraPlayers: [Player(id: 1, name: "Enemy")],
            extraEconomies: [PlayerEconomy(playerID: 1, supplyUsed: 0, supplyCap: 40)])
        guard let cc = Phase3TestSupport.spawnCommandCenter(in: sim, at: GridPosition(x: 2, y: 2)),
              let scv = sim.spawnEntity(typeKey: "terran_scv", ownerID: 0,
                                        position: GridPosition(x: 6, y: 2)),
              let marine = sim.spawnEntity(typeKey: "terran_marine", ownerID: 0,
                                           position: GridPosition(x: 10, y: 2)),
              let enemy = sim.spawnEntity(typeKey: "terran_marine", ownerID: 1,
                                          position: GridPosition(x: 12, y: 2)) else {
            fatalError("spawn failed")
        }
        let node = sim.addResourceNode(kind: .mineral, position: GridPosition(x: 8, y: 2), remaining: 500)
        _ = sim.issueGather(workerID: scv, nodeID: node)
        _ = sim.issueTrain(typeKey: "terran_scv", from: cc)
        _ = sim.issueAttack(attackerID: marine, targetID: enemy)
        sim.advance(ticks: 300)
        return sim.state
    }

    func testSameScenarioSameFingerprint() throws {
        let a = try runScenario()
        let b = try runScenario()
        XCTAssertEqual(try DeterministicFingerprint.data(of: a),
                       try DeterministicFingerprint.data(of: b))
    }

    func testDifferentFrameRatesSameTickResult() throws {
        let catalog = try Phase3TestSupport.catalog()
        let extraPlayers = [Player(id: 1, name: "Enemy")]
        let extraEconomies = [PlayerEconomy(playerID: 1, supplyUsed: 0, supplyCap: 20)]
        let simA = try Phase3TestSupport.makeSimulation(
            extraPlayers: extraPlayers, extraEconomies: extraEconomies)
        let simB = try Phase3TestSupport.makeSimulation(
            extraPlayers: extraPlayers, extraEconomies: extraEconomies)
        for sim in [simA, simB] {
            _ = sim.spawnEntity(typeKey: "terran_marine", ownerID: 0, position: GridPosition(x: 4, y: 4))
            _ = sim.spawnEntity(typeKey: "terran_marine", ownerID: 1, position: GridPosition(x: 6, y: 4))
        }
        let a = simA.state.entity(withID: 1)!
        let b = simB.state.entity(withID: 1)!
        _ = simA.issueAttack(attackerID: a.id, targetID: 2)
        _ = simB.issueAttack(attackerID: b.id, targetID: 2)
        _ = simA.advance(elapsedSeconds: 1.0 / 30.0 * 60)
        for _ in 0..<60 { _ = simB.advance(elapsedSeconds: 1.0 / 30.0) }
        XCTAssertEqual(try DeterministicFingerprint.data(of: simA.state),
                       try DeterministicFingerprint.data(of: simB.state))
        XCTAssertNotNil(catalog.unit("terran_marine"))
    }

    func testPhase3StateCodableRoundTrip() throws {
        let state = try runScenario()
        let data = try DeterministicFingerprint.data(of: state)
        let decoded = try JSONDecoder().decode(GameState.self, from: data)
        XCTAssertEqual(decoded, state)
        XCTAssertEqual(try DeterministicFingerprint.data(of: decoded), data)
    }
}

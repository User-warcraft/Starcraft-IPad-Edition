import XCTest
@testable import SharedCore

final class AllRacesDeterminismTests: XCTestCase {
    private func runThreeRaceScenario() throws -> GameState {
        let cat = try Phase3TestSupport.allRacesCatalog()
        let sim = try Phase3TestSupport.makeSimulation(
            minerals: 50000, gas: 50000, supplyCap: 200,
            extraPlayers: [Player(id: 1, name: "Protoss"), Player(id: 2, name: "Zerg")],
            extraEconomies: [
                PlayerEconomy(playerID: 1, resources: Resources(minerals: 50000, gas: 50000),
                              supplyUsed: 0, supplyCap: 200),
                PlayerEconomy(playerID: 2, resources: Resources(minerals: 50000, gas: 50000),
                              supplyUsed: 0, supplyCap: 200)
            ],
            catalog: cat)
        // 三族基地与工人
        guard let cc = sim.spawnEntity(typeKey: "terran_command_center", ownerID: 0, position: GridPosition(x: 2, y: 2)),
              let nexus = sim.spawnEntity(typeKey: "protoss_nexus", ownerID: 1, position: GridPosition(x: 2, y: 16)),
              let hatchery = sim.spawnEntity(typeKey: "zerg_hatchery", ownerID: 2, position: GridPosition(x: 16, y: 16)),
              let scv = sim.spawnEntity(typeKey: "terran_scv", ownerID: 0, position: GridPosition(x: 8, y: 2)),
              let probe = sim.spawnEntity(typeKey: "protoss_probe", ownerID: 1, position: GridPosition(x: 8, y: 16)),
              let drone = sim.spawnEntity(typeKey: "zerg_drone", ownerID: 2, position: GridPosition(x: 16, y: 10)),
              let barracks = sim.spawnEntity(typeKey: "terran_barracks", ownerID: 0, position: GridPosition(x: 8, y: 6)),
              let gateway = sim.spawnEntity(typeKey: "protoss_gateway", ownerID: 1, position: GridPosition(x: 8, y: 12)),
              let pool = sim.spawnEntity(typeKey: "zerg_spawning_pool", ownerID: 2, position: GridPosition(x: 12, y: 16)) else {
            fatalError("spawn failed")
        }
        _ = (cc, nexus, hatchery)
        let m0 = sim.addResourceNode(kind: .mineral, position: GridPosition(x: 10, y: 2), remaining: 500)
        let m1 = sim.addResourceNode(kind: .mineral, position: GridPosition(x: 10, y: 16), remaining: 500)
        let m2 = sim.addResourceNode(kind: .mineral, position: GridPosition(x: 16, y: 8), remaining: 500)
        XCTAssertEqual(sim.issueGather(workerID: scv, nodeID: m0), .issued)
        XCTAssertEqual(sim.issueGather(workerID: probe, nodeID: m1), .issued)
        XCTAssertEqual(sim.issueGather(workerID: drone, nodeID: m2), .issued)
        XCTAssertEqual(sim.issueTrain(typeKey: "terran_marine", from: barracks), .issued)
        XCTAssertEqual(sim.issueTrain(typeKey: "protoss_zealot", from: gateway), .issued)
        XCTAssertEqual(sim.issueTrain(typeKey: "zerg_zergling", from: hatchery), .issued)
        sim.advance(ticks: 300)
        let marine = sim.state.entities.first { $0.typeKey == "terran_marine" }?.id
        let zealot = sim.state.entities.first { $0.typeKey == "protoss_zealot" }?.id
        let ling = sim.state.entities.first { $0.typeKey == "zerg_zergling" }?.id
        if let m = marine, let z = zealot { _ = sim.issueAttack(attackerID: z, targetID: m) }
        if let m = marine, let l = ling { _ = sim.issueAttack(attackerID: m, targetID: l) }
        XCTAssertNotNil(pool)
        sim.advance(ticks: 300)
        return sim.state
    }

    func testThreeRaceScenarioDeterministic() throws {
        let a = try runThreeRaceScenario()
        let b = try runThreeRaceScenario()
        XCTAssertEqual(try DeterministicFingerprint.data(of: a),
                       try DeterministicFingerprint.data(of: b))
    }

    func testThreeRaceStateCodableRoundTrip() throws {
        let state = try runThreeRaceScenario()
        let data = try DeterministicFingerprint.data(of: state)
        let decoded = try JSONDecoder().decode(GameState.self, from: data)
        XCTAssertEqual(decoded, state)
        XCTAssertEqual(try DeterministicFingerprint.data(of: decoded), data)
    }
}

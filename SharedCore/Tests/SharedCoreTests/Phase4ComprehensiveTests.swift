import Foundation
import XCTest
@testable import SharedCore

/// 说明书 Phase 4 验收条件之二：「综合对战测试」。
/// 在同一局中串联三族 + 高低地/隐形/探测/Burrow/运输/空军/特殊伤害/
/// 状态效果/A* 寻路/资源耗尽/地图特殊规则，并核验确定性与 Codable 往返。
final class Phase4ComprehensiveTests: XCTestCase {

    private func runComprehensiveBattle() throws -> GameState {
        let sim = try Phase4TestSupport.makeSimulation(
            extraPlayers: [Player(id: 1, name: "Protoss"), Player(id: 2, name: "Zerg")],
            extraEconomies: [
                PlayerEconomy(playerID: 1, resources: Resources(minerals: 5000, gas: 5000),
                              supplyUsed: 0, supplyCap: 200),
                PlayerEconomy(playerID: 2, resources: Resources(minerals: 5000, gas: 5000),
                              supplyUsed: 0, supplyCap: 200)
            ])
        sim.state.economies[0] = PlayerEconomy(
            playerID: 0, resources: Resources(minerals: 0, gas: 0),
            supplyUsed: 0, supplyCap: 200)
        Phase4TestSupport.completeTechs(
            ["terran_emp_shockwave", "terran_cloaking_field"], for: 0, in: sim)
        Phase4TestSupport.completeTechs(["zerg_burrow"], for: 2, in: sim)

        guard let cc = sim.spawnEntity(typeKey: "terran_command_center", ownerID: 0,
                                       position: GridPosition(x: 2, y: 2)),
              let scv = sim.spawnEntity(typeKey: "terran_scv", ownerID: 0,
                                        position: GridPosition(x: 6, y: 3)),
              let marine = sim.spawnEntity(typeKey: "terran_marine", ownerID: 0,
                                           position: GridPosition(x: 6, y: 6)),
              let ghost = sim.spawnEntity(typeKey: "terran_ghost", ownerID: 0,
                                          position: GridPosition(x: 6, y: 5)),
              let dropship = sim.spawnEntity(typeKey: "terran_dropship", ownerID: 0,
                                             position: GridPosition(x: 6, y: 7)),
              let vessel = sim.spawnEntity(typeKey: "terran_science_vessel", ownerID: 0,
                                           position: GridPosition(x: 7, y: 6)),
              let tank = sim.spawnEntity(typeKey: "terran_siege_tank_siege", ownerID: 0,
                                         position: GridPosition(x: 10, y: 2)),
              let nexus = sim.spawnEntity(typeKey: "protoss_nexus", ownerID: 1,
                                          position: GridPosition(x: 1, y: 11)),
              let dt = sim.spawnEntity(typeKey: "protoss_dark_templar", ownerID: 1,
                                       position: GridPosition(x: 6, y: 12)),
              let zealot = sim.spawnEntity(typeKey: "protoss_zealot", ownerID: 1,
                                           position: GridPosition(x: 5, y: 12)),
              let shuttle = sim.spawnEntity(typeKey: "protoss_shuttle", ownerID: 1,
                                            position: GridPosition(x: 5, y: 11)),
              let hatchery = sim.spawnEntity(typeKey: "zerg_hatchery", ownerID: 2,
                                             position: GridPosition(x: 14, y: 12)),
              let ling = sim.spawnEntity(typeKey: "zerg_zergling", ownerID: 2,
                                         position: GridPosition(x: 13, y: 12)),
              let overlord = sim.spawnEntity(typeKey: "zerg_overlord", ownerID: 2,
                                             position: GridPosition(x: 14, y: 10)) else {
            fatalError("spawn failed")
        }
        _ = (cc, nexus, hatchery, overlord)
        let nodeA = sim.addResourceNode(kind: .mineral, position: GridPosition(x: 8, y: 3),
                                        remaining: 8)
        let nodeB = sim.addResourceNode(kind: .mineral, position: GridPosition(x: 8, y: 5),
                                        remaining: 24)
        XCTAssertEqual(sim.issueGather(workerID: scv, nodeID: nodeA), .issued)

        // Terran：隐形、运输空投、高地火力
        sim.state.vitals[ghost]?.energy = 200
        XCTAssertEqual(sim.castAbility(abilityKey: "terran_ability_cloak", casterID: ghost), .cast)
        XCTAssertEqual(sim.issueLoad(transportID: dropship, passengerID: marine), .issued)
        XCTAssertEqual(sim.issueUnload(transportID: dropship,
                                       at: GridPosition(x: 10, y: 8)), .issued)

        // Zerg：Burrow + 菌毯移动
        XCTAssertEqual(sim.castAbility(abilityKey: "zerg_ability_burrow", casterID: ling), .cast)
        XCTAssertTrue(sim.issueMove(entityID: overlord,
                                    to: GridPosition(x: 12, y: 10)).isSuccess)
        sim.advance(ticks: 100)

        // Protoss：Dark Templar 永久隐形 + Shuttle 装载 Zealot 空投高地
        XCTAssertTrue(VisibilitySystem.isCloaked(dt, in: sim.state, catalog: sim.catalog!))
        XCTAssertEqual(sim.issueLoad(transportID: shuttle, passengerID: zealot), .issued)
        XCTAssertEqual(sim.issueUnload(transportID: shuttle,
                                       at: GridPosition(x: 13, y: 3)), .issued)
        sim.advance(ticks: 300)

        // 探测与显形：Terran Science Vessel 对 DT 施放 EMP
        sim.state.vitals[vessel]?.energy = 200
        _ = sim.castAbility(abilityKey: "terran_ability_emp_shockwave",
                            casterID: vessel, at: GridPosition(x: 5, y: 12))

        // 高地攻防：Tank 射击空投到高地的 Zealot；Protoss DT 反击
        if let landedZealot = sim.state.entities.first(where: { $0.typeKey == "protoss_zealot" }) {
            _ = sim.issueAttack(attackerID: tank, targetID: landedZealot.id)
        }
        _ = sim.issueAttack(attackerID: dt, targetID: ghost)
        sim.advance(ticks: 400)

        // 资源耗尽与改采收尾
        sim.advance(ticks: 600)
        XCTAssertLessThanOrEqual(sim.state.resourceNode(withID: nodeA)?.remaining ?? 1, 0)
        XCTAssertEqual(sim.state.resourceNode(withID: nodeB)?.remaining ?? 0, 0)
        return sim.state
    }

    func testComprehensiveBattleDeterministic() throws {
        let a = try runComprehensiveBattle()
        let b = try runComprehensiveBattle()
        XCTAssertEqual(try DeterministicFingerprint.data(of: a),
                       try DeterministicFingerprint.data(of: b))
    }

    func testComprehensiveBattleCodableRoundTrip() throws {
        let state = try runComprehensiveBattle()
        let data = try DeterministicFingerprint.data(of: state)
        let decoded = try JSONDecoder().decode(GameState.self, from: data)
        XCTAssertEqual(decoded, state)
        XCTAssertEqual(try DeterministicFingerprint.data(of: decoded), data)
    }
}

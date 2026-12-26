import XCTest
@testable import SharedCore

final class Phase3SystemsTests: XCTestCase {
    func testMiningCycleDeliversMinerals() throws {
        let sim = try Phase3TestSupport.makeSimulation(minerals: 0, gas: 0, supplyCap: 20)
        guard let cc = Phase3TestSupport.spawnCommandCenter(in: sim, at: GridPosition(x: 2, y: 2)) else {
            return XCTFail("CC spawn failed")
        }
        XCTAssertNotNil(cc)
        guard let scv = sim.spawnEntity(typeKey: "terran_scv", ownerID: 0,
                                        position: GridPosition(x: 6, y: 2)) else {
            return XCTFail("SCV spawn failed")
        }
        let node = sim.addResourceNode(kind: .mineral, position: GridPosition(x: 8, y: 2), remaining: 100)
        XCTAssertEqual(sim.issueGather(workerID: scv, nodeID: node), .issued)

        sim.advance(ticks: 200)
        let minerals = sim.state.economies[0]?.resources.minerals ?? 0
        XCTAssertGreaterThanOrEqual(minerals, 8)
        XCTAssertLessThanOrEqual(sim.state.resourceNode(withID: node)?.remaining ?? 100, 92)
    }

    func testBuildAndTrainAndSupplyCap() throws {
        let sim = try Phase3TestSupport.makeSimulation(minerals: 5000, gas: 5000, supplyCap: 10)
        guard let cc = Phase3TestSupport.spawnCommandCenter(in: sim, at: GridPosition(x: 2, y: 2)),
              let scv = sim.spawnEntity(typeKey: "terran_scv", ownerID: 0,
                                        position: GridPosition(x: 6, y: 2)) else {
            return XCTFail("spawn failed")
        }
        let capBefore = sim.state.economies[0]?.supplyCap ?? 0
        XCTAssertEqual(sim.issueBuild(typeKey: "terran_supply_depot",
                                      at: GridPosition(x: 10, y: 2), builderID: scv), .issued)
        sim.advance(ticks: 1201)
        XCTAssertTrue(sim.state.entities.contains { $0.typeKey == "terran_supply_depot" })
        XCTAssertEqual(sim.state.economies[0]?.supplyCap, capBefore + 8)

        let usedBefore = sim.state.economies[0]?.supplyUsed ?? 0
        XCTAssertEqual(sim.issueTrain(typeKey: "terran_scv", from: cc), .issued)
        sim.advance(ticks: 601)
        XCTAssertEqual(sim.state.economies[0]?.supplyUsed, usedBefore + 1)
    }

    func testPrerequisiteGatesProduction() throws {
        let sim = try Phase3TestSupport.makeSimulation()
        guard let barracks = sim.spawnEntity(typeKey: "terran_barracks", ownerID: 0,
                                             position: GridPosition(x: 10, y: 2)) else {
            return XCTFail("barracks spawn failed")
        }
        XCTAssertEqual(sim.issueTrain(typeKey: "terran_firebat", from: barracks), .missingPrerequisite)
        XCTAssertEqual(sim.issueTrain(typeKey: "terran_marine", from: barracks), .issued)
    }

    func testResearchAndStimPackHalvesCooldown() throws {
        let sim = try Phase3TestSupport.makeSimulation()
        guard let academy = sim.spawnEntity(typeKey: "terran_academy", ownerID: 0,
                                            position: GridPosition(x: 10, y: 2)),
              let marine = sim.spawnEntity(typeKey: "terran_marine", ownerID: 0,
                                           position: GridPosition(x: 12, y: 2)) else {
            return XCTFail("spawn failed")
        }
        XCTAssertEqual(sim.issueResearch(upgradeKey: "terran_stim_pack",
                                         playerID: 0, buildingID: academy), .issued)
        sim.advance(ticks: 2401)
        XCTAssertTrue(sim.state.techState(for: 0).hasTech("terran_stim_pack"))

        XCTAssertEqual(sim.castAbility(abilityKey: "terran_ability_stim_pack",
                                       casterID: marine), .cast)
        XCTAssertEqual(sim.state.vitals[marine]?.hp, 30.0)
        XCTAssertEqual(sim.state.vitals[marine]?.stimTicks, 60)

        sim.state.economies[1] = PlayerEconomy(playerID: 1, supplyUsed: 0, supplyCap: 20)
        guard let enemy = sim.spawnEntity(typeKey: "terran_marine", ownerID: 1,
                                          position: GridPosition(x: 15, y: 2)) else {
            return XCTFail("enemy spawn failed")
        }
        XCTAssertEqual(sim.issueAttack(attackerID: marine, targetID: enemy), .issued)
        sim.advance(ticks: 1)
        XCTAssertEqual(sim.state.vitals[enemy]?.hp, 34.0)
        XCTAssertEqual(sim.state.vitals[marine]?.attackCooldown, 7)
    }

    func testCombatAndDeathReleasesSupply() throws {
        let sim = try Phase3TestSupport.makeSimulation()
        sim.state.economies[1] = PlayerEconomy(playerID: 1, supplyUsed: 0, supplyCap: 20)
        guard let marine = sim.spawnEntity(typeKey: "terran_marine", ownerID: 0,
                                           position: GridPosition(x: 5, y: 5)),
              let enemy = sim.spawnEntity(typeKey: "terran_marine", ownerID: 1,
                                          position: GridPosition(x: 7, y: 5)) else {
            return XCTFail("spawn failed")
        }
        XCTAssertEqual(sim.issueAttack(attackerID: marine, targetID: enemy), .issued)
        sim.advance(ticks: 1)
        XCTAssertEqual(sim.state.vitals[enemy]?.hp, 34.0)
        sim.advance(ticks: 17)
        XCTAssertEqual(sim.state.vitals[enemy]?.hp, 28.0)

        // 直接致死并清理：人口释放
        sim.state.vitals[enemy]?.hp = 1
        sim.advance(ticks: 17)
        XCTAssertNil(sim.state.entity(withID: enemy))
        XCTAssertEqual(sim.state.economies[1]?.supplyUsed, 0)
    }

    func testWeaponUpgradeIncreasesDamage() throws {
        let sim = try Phase3TestSupport.makeSimulation()
        sim.state.economies[1] = PlayerEconomy(playerID: 1, supplyUsed: 0, supplyCap: 20)
        guard let marine = sim.spawnEntity(typeKey: "terran_marine", ownerID: 0,
                                           position: GridPosition(x: 5, y: 5)),
              let enemy = sim.spawnEntity(typeKey: "terran_marine", ownerID: 1,
                                          position: GridPosition(x: 7, y: 5)) else {
            return XCTFail("spawn failed")
        }
        var tech = sim.state.techState(for: 0)
        tech.addLevel(of: "terran_infantry_weapons_1")
        sim.state.techStates[0] = tech
        XCTAssertEqual(sim.issueAttack(attackerID: marine, targetID: enemy), .issued)
        sim.advance(ticks: 1)
        XCTAssertEqual(sim.state.vitals[enemy]?.hp, 33.0)
    }

    func testEmpLockdownMatrixYamatoAndSiegeMode() throws {
        let sim = try Phase3TestSupport.makeSimulation()
        sim.state.economies[1] = PlayerEconomy(playerID: 1, supplyUsed: 0, supplyCap: 40)
        guard let vessel = sim.spawnEntity(typeKey: "terran_science_vessel", ownerID: 0,
                                           position: GridPosition(x: 5, y: 5)),
              let ghost = sim.spawnEntity(typeKey: "terran_ghost", ownerID: 0,
                                          position: GridPosition(x: 5, y: 6)),
              let tank = sim.spawnEntity(typeKey: "terran_siege_tank", ownerID: 0,
                                         position: GridPosition(x: 5, y: 7)),
              let bc = sim.spawnEntity(typeKey: "terran_battlecruiser", ownerID: 0,
                                       position: GridPosition(x: 5, y: 8)),
              let friendly = sim.spawnEntity(typeKey: "terran_marine", ownerID: 0,
                                             position: GridPosition(x: 6, y: 5)),
              let enemy = sim.spawnEntity(typeKey: "terran_marine", ownerID: 1,
                                          position: GridPosition(x: 7, y: 5)) else {
            return XCTFail("spawn failed")
        }
        sim.state.vitals[vessel]?.energy = 200
        sim.state.vitals[ghost]?.energy = 200
        sim.state.vitals[bc]?.energy = 200
        sim.state.vitals[enemy]?.shields = 20
        var tech = sim.state.techState(for: 0)
        tech.completeTech("terran_emp_shockwave")
        tech.completeTech("terran_lockdown")
        tech.completeTech("terran_yamato_gun")
        tech.completeTech("terran_siege_tech")
        sim.state.techStates[0] = tech

        // EMP 清零护盾与能量（含半径内友方）
        XCTAssertEqual(sim.castAbility(abilityKey: "terran_ability_emp_shockwave",
                                       casterID: vessel, targetID: enemy), .cast)
        XCTAssertEqual(sim.state.vitals[enemy]?.shields, 0)
        XCTAssertEqual(sim.state.vitals[friendly]?.energy, 0)

        // Defensive Matrix 吸收 250
        sim.state.vitals[vessel]?.energy = 200
        XCTAssertEqual(sim.castAbility(abilityKey: "terran_ability_defensive_matrix",
                                       casterID: vessel, targetID: friendly), .cast)
        XCTAssertEqual(sim.state.vitals[friendly]?.matrixShield, 250)

        // Lockdown 禁止机械目标移动
        XCTAssertEqual(sim.castAbility(abilityKey: "terran_ability_lockdown",
                                       casterID: ghost, targetID: tank), .cast)
        XCTAssertEqual(sim.state.vitals[tank]?.lockdownTicks, 2097)
        let origin = sim.state.entity(withID: tank)!.position
        _ = MovementSystem.issueMove(entityID: tank, from: origin,
                                     to: GridPosition(x: 12, y: 12), speed: 0.2,
                                     in: &sim.state)
        sim.advance(ticks: 10)
        XCTAssertEqual(sim.state.entity(withID: tank)?.position, origin)

        // Yamato Cannon 260 Explosive 对小体型 = 130 伤害，目标死亡
        XCTAssertEqual(sim.castAbility(abilityKey: "terran_ability_yamato_cannon",
                                       casterID: bc, targetID: enemy), .cast)
        XCTAssertNil(sim.state.entity(withID: enemy))

        // Siege Mode 切换武器（先解除 Lockdown 以允许施法）
        sim.state.vitals[tank]?.lockdownTicks = 0
        XCTAssertEqual(sim.castAbility(abilityKey: "terran_ability_siege_mode",
                                       casterID: tank), .cast)
        XCTAssertEqual(sim.state.entity(withID: tank)?.typeKey, "terran_siege_tank_siege")
    }
}

import Foundation
import XCTest
@testable import SharedCore

/// 说明书 Phase 4「独立机制测试」：逐项覆盖高低地、隐形、探测、Burrow、
/// 运输、空中单位、特殊伤害、状态效果、复杂寻路、资源耗尽、地图特殊规则。
final class Phase4MechanismTests: XCTestCase {

    // MARK: - 地图特殊规则与高低地

    func testMapRulesLoadingAndValidation() throws {
        let loaded = try Phase4TestSupport.loadedMap()
        XCTAssertEqual(loaded.rules.ramps.count, 2)
        XCTAssertEqual(loaded.rules.creepCells.count, 24)
        XCTAssertEqual(loaded.rules.effectiveSight(
            baseSight: 6, at: GridPosition(x: 13, y: 3), in: loaded.grid), 7)
        XCTAssertEqual(loaded.rules.effectiveSight(
            baseSight: 6, at: GridPosition(x: 6, y: 5), in: loaded.grid), 6)
        // 悬崖阻挡：必须经坡道 (11,3)/(11,4) 上高地
        XCTAssertFalse(loaded.rules.canGroundStep(
            from: GridPosition(x: 10, y: 3), to: GridPosition(x: 12, y: 3), in: loaded.grid))
        XCTAssertTrue(loaded.rules.canGroundStep(
            from: GridPosition(x: 10, y: 3), to: GridPosition(x: 11, y: 3), in: loaded.grid))
        XCTAssertTrue(loaded.rules.canGroundStep(
            from: GridPosition(x: 11, y: 3), to: GridPosition(x: 12, y: 3), in: loaded.grid))

        let bad = """
        {"name":"bad","width":4,"height":4,"rules":{"ramps":[[9,9]]}}
        """.data(using: .utf8)!
        XCTAssertThrowsError(try MapLoader.loadMap(from: bad))
    }

    func testHighGroundMovementCliffAndRamp() throws {
        let sim = try Phase4TestSupport.makeSimulation()
        guard let marine = sim.spawnEntity(typeKey: "terran_marine", ownerID: 0,
                                           position: GridPosition(x: 10, y: 3)) else {
            return XCTFail("spawn failed")
        }
        // 悬崖不可直跨，A* 必须绕行坡道 (11,3) 才能上高地
        let result = sim.issueMove(entityID: marine, to: GridPosition(x: 13, y: 3))
        guard case .issued(let path) = result else {
            return XCTFail("expected path through ramp")
        }
        XCTAssertTrue(path.contains(GridPosition(x: 11, y: 3)))
        XCTAssertTrue(Phase4TestSupport.advance(until: {
            $0.state.entity(withID: marine)?.position == GridPosition(x: 13, y: 3)
        }, maxTicks: 500, in: sim))
    }

    func testHighGroundCombatRangeAndMeleeBlock() throws {
        let sim = try Phase4TestSupport.makeSimulation()
        guard let attacker = sim.spawnEntity(typeKey: "terran_marine", ownerID: 0,
                                             position: GridPosition(x: 13, y: 5)),
              let defender = sim.spawnEntity(typeKey: "terran_marine", ownerID: 1,
                                             position: GridPosition(x: 8, y: 5)) else {
            return XCTFail("spawn failed")
        }
        // 距离 5 = 基础射程 4 + 高地射程加成 1
        XCTAssertEqual(sim.issueAttack(attackerID: attacker, targetID: defender), .issued)
        sim.advance(ticks: 1)
        XCTAssertLessThan(sim.state.vitals[defender]?.hp ?? 40, 40)

        // 反向：低地打高地，距离 5 超出射程 4
        let sim2 = try Phase4TestSupport.makeSimulation()
        guard let low = sim2.spawnEntity(typeKey: "terran_marine", ownerID: 0,
                                         position: GridPosition(x: 8, y: 5)),
              let high = sim2.spawnEntity(typeKey: "terran_marine", ownerID: 1,
                                          position: GridPosition(x: 13, y: 5)) else {
            return XCTFail("spawn failed")
        }
        XCTAssertEqual(sim2.issueAttack(attackerID: low, targetID: high), .issued)
        sim2.advance(ticks: 20)
        XCTAssertEqual(sim2.state.vitals[high]?.hp, 40)

        // 近战不能跨高度差攻击（(12,3) 高地 → (11,3) 坡道平地）
        let sim3 = try Phase4TestSupport.makeSimulation()
        guard let zealot = sim3.spawnEntity(typeKey: "protoss_zealot", ownerID: 0,
                                            position: GridPosition(x: 12, y: 3)),
              let victim = sim3.spawnEntity(typeKey: "terran_marine", ownerID: 1,
                                            position: GridPosition(x: 11, y: 3)) else {
            return XCTFail("spawn failed")
        }
        XCTAssertEqual(sim3.issueAttack(attackerID: zealot, targetID: victim), .issued)
        sim3.advance(ticks: 30)
        XCTAssertEqual(sim3.state.vitals[victim]?.hp, 40)
        XCTAssertEqual(sim3.state.vitals[victim]?.shields, 0)
    }

    func testHighGroundDamageBonusRule() throws {
        func run(bonus: Double) throws -> Double {
            let rules = MapRules(highGroundDamageBonus: bonus)
            let sim = try Phase4TestSupport.makeSimulation(rules: rules)
            guard let attacker = sim.spawnEntity(typeKey: "terran_marine", ownerID: 0,
                                                 position: GridPosition(x: 13, y: 5)),
                  let defender = sim.spawnEntity(typeKey: "terran_marine", ownerID: 1,
                                                 position: GridPosition(x: 10, y: 5)) else {
                fatalError("spawn failed")
            }
            XCTAssertEqual(sim.issueAttack(attackerID: attacker, targetID: defender), .issued)
            sim.advance(ticks: 1)
            return 40.0 - (sim.state.vitals[defender]?.hp ?? 40)
        }
        XCTAssertEqual(try run(bonus: 0.0), 6.0)
        XCTAssertEqual(try run(bonus: 0.5), 9.0)
    }

    // MARK: - 复杂寻路与空中单位

    func testAStarDiagonalPathAndNoCornerCutting() throws {
        let map = GridMap(width: 10, height: 10)
        let result = AStarPathfinder.findPath(
            from: GridPosition(x: 1, y: 1), to: GridPosition(x: 8, y: 8), in: map)
        let path = try XCTUnwrap(result.positions)
        XCTAssertEqual(path.first, GridPosition(x: 1, y: 1))
        XCTAssertEqual(path.last, GridPosition(x: 8, y: 8))
        XCTAssertEqual(path.count, 8) // 7 步对角
        XCTAssertEqual(path, AStarPathfinder.findPath(
            from: GridPosition(x: 1, y: 1), to: GridPosition(x: 8, y: 8), in: map).positions)

        var blocked = map
        blocked.setTerrain(.wall, at: GridPosition(x: 2, y: 2))
        let detour = AStarPathfinder.findPath(
            from: GridPosition(x: 1, y: 1), to: GridPosition(x: 3, y: 3), in: blocked)
        let detourPath = try XCTUnwrap(detour.positions)
        for i in 1..<detourPath.count {
            let a = detourPath[i - 1], b = detourPath[i]
            if a.x != b.x && a.y != b.y {
                XCTAssertTrue(blocked.isPassable(GridPosition(x: a.x, y: b.y)))
                XCTAssertTrue(blocked.isPassable(GridPosition(x: b.x, y: a.y)))
            }
        }
    }

    func testAirUnitIgnoresWaterAndGroundBuildings() throws {
        let sim = try Phase4TestSupport.makeSimulation()
        guard let wraith = sim.spawnEntity(typeKey: "terran_wraith", ownerID: 0,
                                           position: GridPosition(x: 8, y: 7)) else {
            return XCTFail("spawn failed")
        }
        // 水面 (9,8)：空军可飞越，地面单位不可进入
        XCTAssertTrue(sim.issueMove(entityID: wraith, to: GridPosition(x: 9, y: 8)).isSuccess)
        XCTAssertTrue(Phase4TestSupport.advance(until: {
            $0.state.entity(withID: wraith)?.position == GridPosition(x: 9, y: 8)
        }, maxTicks: 100, in: sim))

        let sim2 = try Phase4TestSupport.makeSimulation()
        guard let bunker = sim2.spawnEntity(typeKey: "terran_bunker", ownerID: 0,
                                            position: GridPosition(x: 3, y: 3)),
              let flyer = sim2.spawnEntity(typeKey: "terran_wraith", ownerID: 0,
                                           position: GridPosition(x: 4, y: 2)),
              let walker = sim2.spawnEntity(typeKey: "terran_marine", ownerID: 0,
                                            position: GridPosition(x: 4, y: 2)) else {
            return XCTFail("spawn failed")
        }
        _ = bunker
        let flyResult = sim2.issueMove(entityID: flyer, to: GridPosition(x: 4, y: 6))
        let walkResult = sim2.issueMove(entityID: walker, to: GridPosition(x: 4, y: 6))
        guard case .issued(let flyPath) = flyResult,
              case .issued(let walkPath) = walkResult else {
            return XCTFail("both paths should exist")
        }
        XCTAssertTrue(flyPath.contains(GridPosition(x: 4, y: 4)))
        XCTAssertFalse(walkPath.contains(GridPosition(x: 4, y: 4)))
    }

    // MARK: - 隐形、探测、Burrow

    func testCloakPermanentCloakAndEmpReveal() throws {
        let sim = try Phase4TestSupport.makeSimulation(
            extraPlayers: [Player(id: 1, name: "Terran")],
            extraEconomies: [PlayerEconomy(playerID: 1, supplyUsed: 0, supplyCap: 200)])
        guard let ghost = sim.spawnEntity(typeKey: "terran_ghost", ownerID: 0,
                                          position: GridPosition(x: 5, y: 5)),
              let dt = sim.spawnEntity(typeKey: "protoss_dark_templar", ownerID: 0,
                                       position: GridPosition(x: 5, y: 6)),
              let marine = sim.spawnEntity(typeKey: "terran_marine", ownerID: 1,
                                           position: GridPosition(x: 7, y: 5)) else {
            return XCTFail("spawn failed")
        }
        XCTAssertTrue(VisibilitySystem.isCloaked(dt, in: sim.state, catalog: sim.catalog!))
        sim.state.vitals[ghost]?.energy = 200
        XCTAssertEqual(sim.castAbility(abilityKey: "terran_ability_cloak", casterID: ghost), .cast)
        XCTAssertTrue(sim.state.vitals[ghost]?.cloaked == true)
        XCTAssertEqual(sim.issueAttack(attackerID: marine, targetID: ghost), .targetHidden)
        XCTAssertEqual(sim.issueAttack(attackerID: marine, targetID: dt), .targetHidden)

        // EMP 显形（ spawned 后探测单位会暴露目标，因此先完成无探测断言再引入）
        guard let vessel = sim.spawnEntity(typeKey: "terran_science_vessel", ownerID: 1,
                                           position: GridPosition(x: 7, y: 6)) else {
            return XCTFail("spawn failed")
        }
        Phase4TestSupport.completeTechs(["terran_emp_shockwave"], for: 1, in: sim)
        sim.state.vitals[vessel]?.energy = 200
        XCTAssertEqual(sim.castAbility(abilityKey: "terran_ability_emp_shockwave",
                                       casterID: vessel, at: GridPosition(x: 5, y: 5)), .cast)
        XCTAssertFalse(sim.state.vitals[ghost]?.cloaked == true)
        XCTAssertEqual(sim.issueAttack(attackerID: marine, targetID: ghost), .issued)
        CombatSystem.clearOrder(entityID: marine, in: &sim.state)

        // 能量型隐形持续耗能
        sim.state.vitals[ghost]?.cloaked = true
        sim.state.vitals[ghost]?.energy = 200
        sim.advance(ticks: 300)
        XCTAssertLessThan(sim.state.vitals[ghost]?.energy ?? 200, 200)
    }

    func testDetectionRangeAndVisibilityHold() throws {
        let sim = try Phase4TestSupport.makeSimulation(
            extraPlayers: [Player(id: 1, name: "Terran")],
            extraEconomies: [PlayerEconomy(playerID: 1, supplyUsed: 0, supplyCap: 200)])
        guard let ling = sim.spawnEntity(typeKey: "zerg_zergling", ownerID: 0,
                                         position: GridPosition(x: 5, y: 5)),
              let marine = sim.spawnEntity(typeKey: "terran_marine", ownerID: 1,
                                           position: GridPosition(x: 7, y: 5)) else {
            return XCTFail("spawn failed")
        }
        Phase4TestSupport.completeTechs(["zerg_burrow"], for: 0, in: sim)
        XCTAssertEqual(sim.castAbility(abilityKey: "zerg_ability_burrow", casterID: ling), .cast)
        XCTAssertEqual(sim.issueAttack(attackerID: marine, targetID: ling), .targetHidden)

        guard let overlord = sim.spawnEntity(typeKey: "zerg_overlord", ownerID: 1,
                                             position: GridPosition(x: 9, y: 5)) else {
            return XCTFail("spawn failed")
        }
        sim.stepOneTick()
        XCTAssertGreaterThan(sim.state.vitals[ling]?.detectedTicks ?? 0, 0)
        XCTAssertEqual(sim.issueAttack(attackerID: marine, targetID: ling), .issued)

        sim.state.removeEntity(overlord)
        sim.advance(ticks: 20)
        XCTAssertEqual(sim.state.vitals[ling]?.detectedTicks, 0)
        XCTAssertEqual(sim.issueAttack(attackerID: marine, targetID: ling), .targetHidden)
    }

    // MARK: - 运输、空投、状态效果

    func testTransportLoadUnloadAndAirDrop() throws {
        let sim = try Phase4TestSupport.makeSimulation()
        guard let dropship = sim.spawnEntity(typeKey: "terran_dropship", ownerID: 0,
                                             position: GridPosition(x: 4, y: 4)),
              let marine = sim.spawnEntity(typeKey: "terran_marine", ownerID: 0,
                                           position: GridPosition(x: 4, y: 5)) else {
            return XCTFail("spawn failed")
        }
        XCTAssertEqual(sim.issueLoad(transportID: dropship, passengerID: marine), .issued)
        XCTAssertNil(sim.state.entity(withID: marine))
        XCTAssertEqual(sim.state.transports[dropship]?.cargoUsed, 1)

        // 空投到水域对岸 (10,8)
        XCTAssertEqual(sim.issueUnload(transportID: dropship,
                                       at: GridPosition(x: 10, y: 8)), .issued)
        XCTAssertTrue(Phase4TestSupport.advance(until: {
            $0.state.entity(withID: marine) != nil
        }, maxTicks: 400, in: sim))
        let landed = try XCTUnwrap(sim.state.entity(withID: marine))
        XCTAssertTrue(sim.state.map?.isPassable(landed.position) == true)
        XCTAssertNil(sim.state.transports[dropship])
    }

    func testTransportCapacityAndDestroyedReleasesPassengers() throws {
        let sim = try Phase4TestSupport.makeSimulation()
        guard let dropship = sim.spawnEntity(typeKey: "terran_dropship", ownerID: 0,
                                             position: GridPosition(x: 4, y: 4)) else {
            return XCTFail("spawn failed")
        }
        var spots: [GridPosition] = []
        for dy in -2...2 {
            for dx in -2...2 where abs(dx) + abs(dy) <= 2 && !(dx == 0 && dy == 0) {
                spots.append(GridPosition(x: 4 + dx, y: 4 + dy))
            }
        }
        var passengers: [EntityID] = []
        for pos in spots.prefix(8) {
            guard let m = sim.spawnEntity(typeKey: "terran_marine", ownerID: 0,
                                          position: pos) else { continue }
            passengers.append(m)
        }
        XCTAssertEqual(passengers.count, 8)
        for m in passengers {
            XCTAssertEqual(sim.issueLoad(transportID: dropship, passengerID: m), .issued)
        }
        guard let extra = sim.spawnEntity(typeKey: "terran_marine", ownerID: 0,
                                          position: spots[8]) else {
            return XCTFail("spawn failed")
        }
        XCTAssertEqual(sim.issueLoad(transportID: dropship, passengerID: extra), .noCargoSpace)

        // 运输机被击毁 → 乘客迫降释放
        sim.state.vitals[dropship]?.hp = 0
        sim.state.vitals[dropship]?.isAlive = false
        CombatSystem.cleanupDeadEntities(in: &sim.state, catalog: sim.catalog!)
        XCTAssertNil(sim.state.entity(withID: dropship))
        XCTAssertEqual(passengers.filter { sim.state.entity(withID: $0) != nil }.count, 8)
    }

    // MARK: - 特殊伤害与状态效果交互

    func testSplashFalloffAndFriendlyFireRule() throws {
        func run(friendlyFire: Bool) throws -> [Double] {
            let rules = MapRules(splashFriendlyFire: friendlyFire)
            let sim = try Phase4TestSupport.makeSimulation(rules: rules)
            guard let tank = sim.spawnEntity(typeKey: "terran_siege_tank_siege", ownerID: 0,
                                             position: GridPosition(x: 2, y: 2)),
                  let center = sim.spawnEntity(typeKey: "terran_marine", ownerID: 1,
                                               position: GridPosition(x: 6, y: 2)),
                  let near = sim.spawnEntity(typeKey: "terran_marine", ownerID: 1,
                                             position: GridPosition(x: 7, y: 2)),
                  let far = sim.spawnEntity(typeKey: "terran_marine", ownerID: 1,
                                            position: GridPosition(x: 8, y: 2)),
                  let ally = sim.spawnEntity(typeKey: "terran_marine", ownerID: 0,
                                             position: GridPosition(x: 6, y: 3)) else {
                fatalError("spawn failed")
            }
            XCTAssertEqual(sim.issueAttack(attackerID: tank, targetID: center), .issued)
            sim.advance(ticks: 1)
            return [
                40 - (sim.state.vitals[center]?.hp ?? 40),
                40 - (sim.state.vitals[near]?.hp ?? 40),
                40 - (sim.state.vitals[far]?.hp ?? 40),
                40 - (sim.state.vitals[ally]?.hp ?? 40)
            ]
        }
        let off = try run(friendlyFire: false)
        // Explosive 对 Small 体型 50% 倍率：70 → 35 → 17.5 → 8.5
        XCTAssertEqual(off[0], 35)
        XCTAssertEqual(off[1], 17.5)
        XCTAssertEqual(off[2], 8.5)
        XCTAssertEqual(off[3], 0)

        let on = try run(friendlyFire: true)
        XCTAssertGreaterThan(on[3], 0)
    }

    func testStatusEffectsInteractWithPhase4Mechanics() throws {
        let sim = try Phase4TestSupport.makeSimulation(
            extraPlayers: [Player(id: 1, name: "Terran")],
            extraEconomies: [PlayerEconomy(playerID: 1, supplyUsed: 0, supplyCap: 200)])
        guard let ghost = sim.spawnEntity(typeKey: "terran_ghost", ownerID: 0,
                                          position: GridPosition(x: 5, y: 5)),
              let marine = sim.spawnEntity(typeKey: "terran_marine", ownerID: 1,
                                           position: GridPosition(x: 7, y: 5)) else {
            return XCTFail("spawn failed")
        }
        sim.state.vitals[ghost]?.energy = 200
        XCTAssertEqual(sim.castAbility(abilityKey: "terran_ability_cloak", casterID: ghost), .cast)
        // 眩晕状态下无法再次施法/取消隐形
        sim.state.vitals[ghost]?.stunTicks = 30
        XCTAssertEqual(sim.castAbility(abilityKey: "terran_ability_cloak", casterID: ghost),
                       .abilityUnavailable)
        XCTAssertTrue(sim.state.vitals[ghost]?.cloaked == true)
        // 隐形 + 潜地以外的状态：EMP 可同时清空能量与显形
        Phase4TestSupport.completeTechs(["terran_emp_shockwave"], for: 1, in: sim)
        guard let vessel = sim.spawnEntity(typeKey: "terran_science_vessel", ownerID: 1,
                                           position: GridPosition(x: 7, y: 6)) else {
            return XCTFail("spawn failed")
        }
        sim.state.vitals[vessel]?.energy = 200
        XCTAssertEqual(sim.castAbility(abilityKey: "terran_ability_emp_shockwave",
                                       casterID: vessel, at: GridPosition(x: 5, y: 5)), .cast)
        XCTAssertFalse(sim.state.vitals[ghost]?.cloaked == true)
        XCTAssertEqual(sim.state.vitals[ghost]?.energy, 0)
        XCTAssertEqual(sim.issueAttack(attackerID: marine, targetID: ghost), .issued)
    }

    // MARK: - 资源耗尽、菌毯规则

    func testResourceDepletionAndAutoRetarget() throws {
        let sim = try Phase4TestSupport.makeSimulation()
        sim.state.economies[0] = PlayerEconomy(
            playerID: 0, resources: Resources(minerals: 0, gas: 0),
            supplyUsed: 0, supplyCap: 200)
        guard sim.spawnEntity(typeKey: "terran_command_center", ownerID: 0,
                              position: GridPosition(x: 4, y: 4)) != nil,
              let worker = sim.spawnEntity(typeKey: "terran_scv", ownerID: 0,
                                           position: GridPosition(x: 8, y: 4)) else {
            return XCTFail("spawn failed")
        }
        let nearNode = sim.addResourceNode(kind: .mineral,
                                           position: GridPosition(x: 9, y: 4), remaining: 8)
        let farNode = sim.addResourceNode(kind: .mineral,
                                          position: GridPosition(x: 10, y: 6), remaining: 16)
        XCTAssertEqual(sim.issueGather(workerID: worker, nodeID: nearNode), .issued)
        XCTAssertTrue(Phase4TestSupport.advance(until: {
            $0.state.resourceNode(withID: nearNode)?.remaining == 0
        }, maxTicks: 600, in: sim))
        XCTAssertTrue(Phase4TestSupport.advance(until: {
            $0.state.workerStates[worker]?.nodeID == farNode
        }, maxTicks: 400, in: sim))
        XCTAssertTrue(Phase4TestSupport.advance(until: {
            $0.state.resourceNode(withID: farNode)?.remaining == 0
        }, maxTicks: 1200, in: sim))
        sim.advance(ticks: 150)
        XCTAssertEqual(sim.state.economies[0]?.resources.minerals, 24)
        XCTAssertEqual(sim.state.workerStates[worker]?.phase, .idle)
        XCTAssertEqual(MiningSystem.issueGather(workerID: worker, nodeID: nearNode,
                                               in: &sim.state, catalog: sim.catalog!),
                       .nodeExhausted)
    }

    func testCreepSpeedRuleIsZergGroundOnly() throws {
        let loaded = try Phase4TestSupport.loadedMap()
        let rules = loaded.rules
        let cat = try Phase4TestSupport.catalog()
        let zergling = try XCTUnwrap(cat.unit("zerg_zergling"))
        let marine = try XCTUnwrap(cat.unit("terran_marine"))
        let creepCell = GridPosition(x: 3, y: 11)
        XCTAssertEqual(rules.groundSpeedMultiplier(for: zergling, at: creepCell), 1.25)
        XCTAssertEqual(rules.groundSpeedMultiplier(for: marine, at: creepCell), 1.0)

        let sim = try Phase4TestSupport.makeSimulation()
        guard let ling = sim.spawnEntity(typeKey: "zerg_zergling", ownerID: 0,
                                         position: GridPosition(x: 3, y: 11)) else {
            return XCTFail("spawn failed")
        }
        XCTAssertTrue(sim.issueMove(entityID: ling,
                                    to: GridPosition(x: 7, y: 11)).isSuccess)
        sim.advance(ticks: 35)
        let creepX = sim.state.entity(withID: ling)?.position.x ?? 0

        let plainSim = try Phase4TestSupport.makeSimulation(
            rules: MapRules(highGroundSightBonus: 1, creepCells: []))
        guard let plainLing = plainSim.spawnEntity(typeKey: "zerg_zergling", ownerID: 0,
                                                   position: GridPosition(x: 3, y: 11)) else {
            return XCTFail("spawn failed")
        }
        XCTAssertTrue(plainSim.issueMove(entityID: plainLing,
                                         to: GridPosition(x: 7, y: 11)).isSuccess)
        plainSim.advance(ticks: 35)
        XCTAssertGreaterThan(creepX, plainSim.state.entity(withID: plainLing)?.position.x ?? 0)
    }
}

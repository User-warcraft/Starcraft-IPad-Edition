import XCTest
@testable import SharedCore

final class AllRacesSystemsTests: XCTestCase {
    private func makeSim(_ catalog: ContentCatalog,
                         minerals: Int = 50000, gas: Int = 50000,
                         supplyCap: Int = 200,
                         extraPlayers: [Player] = [],
                         extraEconomies: [PlayerEconomy] = []) throws -> Simulation {
        try Phase3TestSupport.makeSimulation(
            minerals: minerals, gas: gas, supplyCap: supplyCap,
            extraPlayers: extraPlayers, extraEconomies: extraEconomies,
            catalog: catalog)
    }

    private func completeTechs(_ keys: [String], for playerID: PlayerID, in sim: Simulation) {
        var tech = sim.state.techState(for: playerID)
        for k in keys { tech.completeTech(k) }
        sim.state.techStates[playerID] = tech
    }

    // MARK: - 三族采集

    func testProtossMiningCycleMineralsAndGas() throws {
        let cat = try Phase3TestSupport.allRacesCatalog()
        let sim = try makeSim(cat, minerals: 0, gas: 0)
        guard let nexus = sim.spawnEntity(typeKey: "protoss_nexus", ownerID: 0, position: GridPosition(x: 2, y: 2)),
              let probe = sim.spawnEntity(typeKey: "protoss_probe", ownerID: 0, position: GridPosition(x: 8, y: 2)),
              let assim = sim.spawnEntity(typeKey: "protoss_assimilator", ownerID: 0, position: GridPosition(x: 12, y: 6)) else {
            return XCTFail("spawn failed")
        }
        XCTAssertNotNil(nexus)
        XCTAssertNotNil(assim)
        let mNode = sim.addResourceNode(kind: .mineral, position: GridPosition(x: 10, y: 2), remaining: 500)
        let gNode = sim.addResourceNode(kind: .gas, position: GridPosition(x: 16, y: 2), remaining: 500)
        XCTAssertEqual(sim.issueGather(workerID: probe, nodeID: mNode), .issued)
        sim.advance(ticks: 400)
        XCTAssertGreaterThanOrEqual(sim.state.economies[0]?.resources.minerals ?? 0, 8)
        XCTAssertEqual(sim.issueGather(workerID: probe, nodeID: gNode), .issued)
        sim.advance(ticks: 400)
        XCTAssertGreaterThanOrEqual(sim.state.economies[0]?.resources.gas ?? 0, 8)
    }

    func testZergMiningCycleMineralsAndGas() throws {
        let cat = try Phase3TestSupport.allRacesCatalog()
        let sim = try makeSim(cat, minerals: 0, gas: 0)
        guard let hatchery = sim.spawnEntity(typeKey: "zerg_hatchery", ownerID: 0, position: GridPosition(x: 2, y: 2)),
              let drone = sim.spawnEntity(typeKey: "zerg_drone", ownerID: 0, position: GridPosition(x: 7, y: 2)),
              let extractor = sim.spawnEntity(typeKey: "zerg_extractor", ownerID: 0, position: GridPosition(x: 11, y: 6)) else {
            return XCTFail("spawn failed")
        }
        XCTAssertNotNil(hatchery)
        XCTAssertNotNil(extractor)
        let mNode = sim.addResourceNode(kind: .mineral, position: GridPosition(x: 9, y: 2), remaining: 500)
        let gNode = sim.addResourceNode(kind: .gas, position: GridPosition(x: 15, y: 2), remaining: 500)
        XCTAssertEqual(sim.issueGather(workerID: drone, nodeID: mNode), .issued)
        sim.advance(ticks: 400)
        XCTAssertGreaterThanOrEqual(sim.state.economies[0]?.resources.minerals ?? 0, 8)
        XCTAssertEqual(sim.issueGather(workerID: drone, nodeID: gNode), .issued)
        sim.advance(ticks: 400)
        XCTAssertGreaterThanOrEqual(sim.state.economies[0]?.resources.gas ?? 0, 8)
    }

    // MARK: - 三族生产与升级

    func testProtossProductionAndUpgradeEffects() throws {
        let cat = try Phase3TestSupport.allRacesCatalog()
        let sim = try makeSim(cat)
        guard let nexus = sim.spawnEntity(typeKey: "protoss_nexus", ownerID: 0, position: GridPosition(x: 2, y: 2)),
              let pylon = sim.spawnEntity(typeKey: "protoss_pylon", ownerID: 0, position: GridPosition(x: 7, y: 2)),
              let gateway = sim.spawnEntity(typeKey: "protoss_gateway", ownerID: 0, position: GridPosition(x: 10, y: 2)),
              let forge = sim.spawnEntity(typeKey: "protoss_forge", ownerID: 0, position: GridPosition(x: 10, y: 6)),
              let core = sim.spawnEntity(typeKey: "protoss_cybernetics_core", ownerID: 0, position: GridPosition(x: 14, y: 2)) else {
            return XCTFail("spawn failed")
        }
        XCTAssertNotNil(nexus)
        XCTAssertNotNil(pylon)
        XCTAssertNotNil(core)
        XCTAssertEqual(sim.issueTrain(typeKey: "protoss_zealot", from: gateway), .issued)
        sim.advance(ticks: 1201)
        let zealot = sim.state.entities.first { $0.typeKey == "protoss_zealot" }?.id
        XCTAssertNotNil(zealot)
        XCTAssertEqual(sim.state.economies[0]?.supplyUsed, 2)

        XCTAssertEqual(sim.issueResearch(upgradeKey: "protoss_ground_weapons_1",
                                         playerID: 0, buildingID: forge), .issued)
        sim.advance(ticks: 7981)
        XCTAssertTrue(sim.state.techState(for: 0).hasTech("protoss_ground_weapons_1"))
        if zealot != nil, let def = cat.unit("protoss_zealot") {
            let dmg = ContentBootstrap.effectiveDamage(def.groundWeapon!, for: def,
                                                       ownerID: 0, in: sim.state, catalog: cat)
            XCTAssertEqual(dmg, 18)
        }
        XCTAssertEqual(sim.issueResearch(upgradeKey: "protoss_singularity_charge",
                                         playerID: 0, buildingID: core), .issued)
        sim.advance(ticks: 3991)
        let dragoon = cat.unit("protoss_dragoon")!
        XCTAssertEqual(ContentBootstrap.effectiveRange(dragoon.groundWeapon!, for: dragoon,
                                                       ownerID: 0, in: sim.state, catalog: cat), 6)
    }

    func testZergProductionAndUpgradeEffects() throws {
        let cat = try Phase3TestSupport.allRacesCatalog()
        let sim = try makeSim(cat)
        guard let hatchery = sim.spawnEntity(typeKey: "zerg_hatchery", ownerID: 0, position: GridPosition(x: 2, y: 2)),
              let pool = sim.spawnEntity(typeKey: "zerg_spawning_pool", ownerID: 0, position: GridPosition(x: 7, y: 2)),
              let evo = sim.spawnEntity(typeKey: "zerg_evolution_chamber", ownerID: 0, position: GridPosition(x: 10, y: 2)),
              let den = sim.spawnEntity(typeKey: "zerg_hydralisk_den", ownerID: 0, position: GridPosition(x: 13, y: 2)) else {
            return XCTFail("spawn failed")
        }
        XCTAssertNotNil(hatchery)
        XCTAssertNotNil(pool)
        XCTAssertNotNil(den)
        XCTAssertEqual(sim.issueTrain(typeKey: "zerg_zergling", from: hatchery), .issued)
        sim.advance(ticks: 841)
        XCTAssertTrue(sim.state.entities.contains { $0.typeKey == "zerg_zergling" })
        XCTAssertEqual(sim.issueResearch(upgradeKey: "zerg_melee_attacks_1",
                                         playerID: 0, buildingID: evo), .issued)
        sim.advance(ticks: 7981)
        let ling = cat.unit("zerg_zergling")!
        XCTAssertEqual(ContentBootstrap.effectiveDamage(ling.groundWeapon!, for: ling,
                                                        ownerID: 0, in: sim.state, catalog: cat), 6)
        XCTAssertEqual(sim.issueResearch(upgradeKey: "zerg_grooved_spines",
                                         playerID: 0, buildingID: den), .issued)
        sim.advance(ticks: 3001)
        let hydra = cat.unit("zerg_hydralisk")!
        XCTAssertEqual(ContentBootstrap.effectiveRange(hydra.groundWeapon!, for: hydra,
                                                       ownerID: 0, in: sim.state, catalog: cat), 5)
    }

    // MARK: - Protoss 技能真实效果

    func testProtossAbilitiesRealEffects() throws {
        let cat = try Phase3TestSupport.allRacesCatalog()
        let sim = try makeSim(cat,
            extraPlayers: [Player(id: 1, name: "Zerg")],
            extraEconomies: [PlayerEconomy(playerID: 1, supplyUsed: 0, supplyCap: 200)])
        guard let ht = sim.spawnEntity(typeKey: "protoss_high_templar", ownerID: 0, position: GridPosition(x: 5, y: 5)),
              let da = sim.spawnEntity(typeKey: "protoss_dark_archon", ownerID: 0, position: GridPosition(x: 5, y: 6)),
              let arbiter = sim.spawnEntity(typeKey: "protoss_arbiter", ownerID: 0, position: GridPosition(x: 5, y: 7)),
              let corsair = sim.spawnEntity(typeKey: "protoss_corsair", ownerID: 0, position: GridPosition(x: 5, y: 8)),
              let marine = sim.spawnEntity(typeKey: "terran_marine", ownerID: 1, position: GridPosition(x: 8, y: 5)),
              let tank = sim.spawnEntity(typeKey: "terran_siege_tank", ownerID: 1, position: GridPosition(x: 9, y: 5)),
              let ally = sim.spawnEntity(typeKey: "protoss_zealot", ownerID: 0, position: GridPosition(x: 8, y: 7)) else {
            return XCTFail("spawn failed")
        }
        completeTechs(["protoss_psionic_storm", "protoss_hallucination", "protoss_maelstrom",
                       "protoss_mind_control", "protoss_recall", "protoss_stasis_field",
                       "protoss_disruption_web"], for: 0, in: sim)
        for id in [ht, da, arbiter, corsair] { sim.state.vitals[id]?.energy = 200 }

        // Psionic Storm：范围 112 总伤害（8×14），无视护甲先扣护盾
        sim.state.vitals[marine]?.shields = 0
        XCTAssertEqual(sim.castAbility(abilityKey: "protoss_ability_psionic_storm",
                                       casterID: ht, at: GridPosition(x: 8, y: 5)), .cast)
        sim.advance(ticks: 241)
        XCTAssertNil(sim.state.entity(withID: marine))

        // Hallucination：产生 2 个幻象，寿命到期自动消失
        XCTAssertEqual(sim.castAbility(abilityKey: "protoss_ability_hallucination",
                                       casterID: ht, targetID: tank), .cast)
        let illusions = sim.state.vitals.values.filter { $0.isHallucination }
        XCTAssertEqual(illusions.count, 2)
        for v in illusions { sim.state.vitals[v.entityID]?.lifespanTicks = 1 }
        sim.advance(ticks: 2)
        XCTAssertEqual(sim.state.vitals.values.filter { $0.isHallucination }.count, 0)

        // Maelstrom：生物眩晕，机械免疫
        sim.state.vitals[ht]?.energy = 200
        XCTAssertEqual(sim.castAbility(abilityKey: "protoss_ability_maelstrom",
                                       casterID: da, at: GridPosition(x: 9, y: 5)), .cast)
        XCTAssertEqual(sim.state.vitals[tank]?.stunTicks, 0)

        // Mind Control：归属转移 + 施法者护盾清零
        sim.state.vitals[da]?.energy = 200
        sim.state.vitals[da]?.shields = 100
        XCTAssertEqual(sim.castAbility(abilityKey: "protoss_ability_mind_control",
                                       casterID: da, targetID: tank), .cast)
        XCTAssertEqual(sim.state.entity(withID: tank)?.ownerID, 0)
        XCTAssertEqual(sim.state.vitals[da]?.shields, 0)

        // Feedback：抽取能量并造成等量伤害
        let vessel = sim.spawnEntity(typeKey: "terran_science_vessel", ownerID: 1,
                                     position: GridPosition(x: 10, y: 6))!
        sim.state.vitals[vessel]?.energy = 150
        sim.state.vitals[da]?.energy = 200
        XCTAssertEqual(sim.castAbility(abilityKey: "protoss_ability_feedback",
                                       casterID: da, targetID: vessel), .cast)
        XCTAssertEqual(sim.state.vitals[vessel]?.energy, 0)

        // Recall：己方单位传送至 Arbiter 附近
        sim.state.setEntityPosition(ally, to: GridPosition(x: 12, y: 12))
        XCTAssertEqual(sim.castAbility(abilityKey: "protoss_ability_recall",
                                       casterID: arbiter, at: GridPosition(x: 12, y: 12)), .cast)
        let afterRecall = sim.state.entity(withID: ally)!.position
        XCTAssertLessThanOrEqual(abs(afterRecall.x - 5) + abs(afterRecall.y - 7), 2)

        // Stasis Field：冻结且无敌
        let enemy2 = sim.spawnEntity(typeKey: "terran_marine", ownerID: 1,
                                     position: GridPosition(x: 11, y: 5))!
        sim.state.vitals[arbiter]?.energy = 200
        XCTAssertEqual(sim.castAbility(abilityKey: "protoss_ability_stasis_field",
                                       casterID: arbiter, at: GridPosition(x: 11, y: 5)), .cast)
        XCTAssertGreaterThan(sim.state.vitals[enemy2]?.stasisTicks ?? 0, 0)

        // Disruption Web：范围内地面单位无法攻击
        sim.state.setEntityPosition(ally, to: GridPosition(x: 8, y: 7))
        sim.state.vitals[corsair]?.energy = 200
        XCTAssertEqual(sim.castAbility(abilityKey: "protoss_ability_disruption_web",
                                       casterID: corsair, at: GridPosition(x: 8, y: 6)), .cast)
        XCTAssertGreaterThan(sim.state.vitals[ally]?.disruptionWebTicks ?? 0, 0)
    }

    // MARK: - Zerg 技能真实效果

    func testZergAbilitiesRealEffects() throws {
        let cat = try Phase3TestSupport.allRacesCatalog()
        let sim = try makeSim(cat,
            extraPlayers: [Player(id: 1, name: "Terran"), Player(id: 2, name: "Protoss")],
            extraEconomies: [PlayerEconomy(playerID: 1, supplyUsed: 0, supplyCap: 200),
                             PlayerEconomy(playerID: 2, supplyUsed: 0, supplyCap: 200)])
        guard let defiler = sim.spawnEntity(typeKey: "zerg_defiler", ownerID: 0, position: GridPosition(x: 5, y: 5)),
              let queen = sim.spawnEntity(typeKey: "zerg_queen", ownerID: 0, position: GridPosition(x: 5, y: 6)),
              let ling = sim.spawnEntity(typeKey: "zerg_zergling", ownerID: 0, position: GridPosition(x: 6, y: 5)),
              let fodder = sim.spawnEntity(typeKey: "zerg_zergling", ownerID: 0, position: GridPosition(x: 5, y: 4)),
              let marine = sim.spawnEntity(typeKey: "terran_marine", ownerID: 1, position: GridPosition(x: 8, y: 5)),
              let tank = sim.spawnEntity(typeKey: "terran_siege_tank", ownerID: 2, position: GridPosition(x: 8, y: 6)) else {
            return XCTFail("spawn failed")
        }
        completeTechs(["zerg_burrow", "zerg_consume", "zerg_ensnare",
                       "zerg_plague", "zerg_spawn_broodling"], for: 0, in: sim)
        sim.state.vitals[defiler]?.energy = 200
        sim.state.vitals[queen]?.energy = 200

        // Consume：牺牲己方单位换取 50 能量
        sim.state.vitals[defiler]?.energy = 100
        XCTAssertEqual(sim.castAbility(abilityKey: "zerg_ability_consume",
                                       casterID: defiler, targetID: fodder), .cast)
        XCTAssertNil(sim.state.entity(withID: fodder))
        XCTAssertEqual(sim.state.vitals[defiler]?.energy, 150)

        // Dark Swarm：范围内地面单位免疫远程攻击
        XCTAssertEqual(sim.castAbility(abilityKey: "zerg_ability_dark_swarm",
                                       casterID: defiler, at: GridPosition(x: 8, y: 5)), .cast)
        XCTAssertGreaterThan(sim.state.vitals[marine]?.darkSwarmTicks ?? 0, 0)
        XCTAssertEqual(sim.issueAttack(attackerID: tank, targetID: marine), .issued)
        sim.advance(ticks: 1)
        XCTAssertEqual(sim.state.vitals[marine]?.hp, 40)

        // Plague：持续扣 HP 但不致死
        sim.state.vitals[defiler]?.energy = 200
        XCTAssertEqual(sim.castAbility(abilityKey: "zerg_ability_plague",
                                       casterID: defiler, at: GridPosition(x: 8, y: 5)), .cast)
        XCTAssertGreaterThan(sim.state.vitals[marine]?.plagueTicks ?? 0, 0)
        sim.advance(ticks: 1201)
        XCTAssertEqual(sim.state.vitals[marine]?.hp, 1)

        // Ensnare：冷却延长
        sim.state.vitals[queen]?.energy = 200
        XCTAssertEqual(sim.castAbility(abilityKey: "zerg_ability_ensnare",
                                       casterID: queen, at: GridPosition(x: 8, y: 5)), .cast)
        XCTAssertGreaterThan(sim.state.vitals[marine]?.ensnareTicks ?? 0, 0)

        // Parasite：附着标记
        sim.state.vitals[queen]?.energy = 200
        XCTAssertEqual(sim.castAbility(abilityKey: "zerg_ability_parasite",
                                       casterID: queen, targetID: tank), .cast)
        XCTAssertEqual(sim.state.vitals[tank]?.parasiteTicks, 999999)

        // Spawn Broodling：击杀地面生物非机械单位并生成 2 个 Broodling
        sim.state.vitals[queen]?.energy = 200
        XCTAssertEqual(sim.castAbility(abilityKey: "zerg_ability_spawn_broodling",
                                       casterID: queen, targetID: marine), .cast)
        XCTAssertNil(sim.state.entity(withID: marine))
        XCTAssertEqual(sim.state.entities.filter { $0.typeKey == "zerg_broodling" }.count, 2)

        // Burrow：切换潜地状态，无探测时免疫攻击
        sim.state.vitals[ling]?.hp = 35
        sim.state.vitals[ling]?.plagueTicks = 0
        sim.state.vitals[ling]?.darkSwarmTicks = 0
        XCTAssertEqual(sim.castAbility(abilityKey: "zerg_ability_burrow", casterID: ling), .cast)
        XCTAssertTrue(sim.state.vitals[ling]?.burrowed == true)
        let gunner = sim.spawnEntity(typeKey: "terran_marine", ownerID: 1,
                                     position: GridPosition(x: 8, y: 5))!
        // Phase 4：无探测时无法锁定潜地目标
        XCTAssertEqual(sim.issueAttack(attackerID: gunner, targetID: ling), .targetHidden)
        sim.advance(ticks: 1)
        XCTAssertEqual(sim.state.vitals[ling]?.hp, 35)
        _ = sim.spawnEntity(typeKey: "zerg_overlord", ownerID: 1,
                            position: GridPosition(x: 9, y: 5))
        sim.advance(ticks: 20)
        XCTAssertEqual(sim.issueAttack(attackerID: gunner, targetID: ling), .issued)
        sim.advance(ticks: 30)
        XCTAssertLessThan(sim.state.vitals[ling]?.hp ?? 35, 35)
    }
}

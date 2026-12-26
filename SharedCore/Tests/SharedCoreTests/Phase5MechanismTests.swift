import Foundation
import XCTest
@testable import SharedCore

final class Phase5MechanismTests: XCTestCase {
    func testDifficultyParametersAndRegistration() throws {
        let easy = AIDifficulty.easy.parameters
        let medium = AIDifficulty.medium.parameters
        let hard = AIDifficulty.hard.parameters
        XCTAssertGreaterThan(easy.decisionIntervalTicks, medium.decisionIntervalTicks)
        XCTAssertGreaterThan(medium.decisionIntervalTicks, hard.decisionIntervalTicks)
        XCTAssertGreaterThan(easy.attackThreshold, medium.attackThreshold)
        XCTAssertGreaterThan(medium.attackThreshold, hard.attackThreshold)
        XCTAssertLessThan(easy.maxDropoffs, medium.maxDropoffs)
        XCTAssertLessThan(medium.maxDropoffs, hard.maxDropoffs)
        XCTAssertFalse(easy.allowExpansion)
        XCTAssertFalse(easy.allowUpgrades)
        XCTAssertTrue(hard.allowExpansion)
        XCTAssertTrue(hard.allowUpgrades)

        let sim = try Phase5TestSupport.makeSimulation()
        XCTAssertNotNil(sim.aiState(for: 0))
        XCTAssertEqual(sim.aiState(for: 0)?.difficulty, .hard)
        sim.enableAI(playerID: 0, difficulty: .easy)
        XCTAssertEqual(sim.aiState(for: 0)?.difficulty, .easy)
        sim.disableAI(playerID: 0)
        XCTAssertNil(sim.aiState(for: 0))
    }

    func testBuildPlanForAllRaces() throws {
        let cat = try Phase5TestSupport.catalog()
        for race in [Race.terran, .protoss, .zerg] {
            let plan = try XCTUnwrap(AIBuildPlan.for(race, in: cat))
            XCTAssertEqual(plan.race, race)
            XCTAssertEqual(cat.unit(plan.workerKey)?.isWorker, true)
            XCTAssertEqual(cat.unit(plan.supplyKey)?.isBuilding, true)
            XCTAssertEqual(cat.unit(plan.dropoffKey)?.isResourceDropoff, true)
            XCTAssertEqual(cat.unit(plan.refineryKey)?.isGasRefinery, true)
            XCTAssertFalse(plan.buildOrder.isEmpty)
            XCTAssertFalse(plan.unitPriorities.isEmpty)
            XCTAssertFalse(plan.upgradePriorities.isEmpty)
            XCTAssertTrue(plan.buildOrder.allSatisfy { cat.unit($0)?.isBuilding == true })
            XCTAssertTrue(plan.unitPriorities.allSatisfy { cat.unit($0)?.producedAt != nil })
            XCTAssertTrue(plan.upgradePriorities.allSatisfy { cat.upgrade($0) != nil })
        }
    }

    func testAIGathersResourcesIndependently() throws {
        let sim = try Phase5TestSupport.makeSimulation(initialMinerals: 100)
        XCTAssertTrue(Phase5TestSupport.advance(until: {
            ($0.aiState(for: 0)?.stats.gatheringAssignments ?? 0) >= 4
        }, maxTicks: 120, in: sim))
        let before = sim.state.economies[0]?.resources.minerals ?? 0
        XCTAssertTrue(Phase5TestSupport.advance(until: {
            ($0.state.economies[0]?.resources.minerals ?? 0) > before + 8
        }, maxTicks: 1200, in: sim))
        XCTAssertGreaterThan(sim.aiState(for: 0)?.stats.gatheringAssignments ?? 0, 0)
    }

    func testAIConstructsBuildingsInOrder() throws {
        let sim = try Phase5TestSupport.makeSimulation()
        XCTAssertTrue(Phase5TestSupport.advance(until: {
            Phase5TestSupport.owned(0, in: $0) { e, def in
                def.isBuilding && e.typeKey != "terran_command_center"
            }.count >= 2
        }, maxTicks: 3200, in: sim))
        let buildingKeys = Set(Phase5TestSupport.owned(0, in: sim) { _, def in
            def.isBuilding
        }.map { $0.typeKey })
        XCTAssertTrue(buildingKeys.contains("terran_barracks"))
        XCTAssertGreaterThanOrEqual(sim.aiState(for: 0)?.stats.buildingsPlaced ?? 0, 2)
    }

    func testAITrainsWorkersAndCombatUnits() throws {
        let sim = try Phase5TestSupport.makeSimulation(initialMinerals: 1500, player0Workers: 2)
        XCTAssertTrue(Phase5TestSupport.advance(until: {
            Phase5TestSupport.owned(0, in: $0) { _, def in
                !def.isBuilding && !def.isWorker && def.groundWeapon != nil
            }.count >= 2
        }, maxTicks: 4000, in: sim))
        let workers = Phase5TestSupport.owned(0, in: sim) { _, def in def.isWorker }
        XCTAssertGreaterThan(workers.count, 2)
        XCTAssertGreaterThanOrEqual(sim.aiState(for: 0)?.stats.unitsTrained ?? 0, 2)
    }

    func testAIRespectsSupplyAndExpandsSupplyCap() throws {
        // 初始人口上限恰为主基地 +10，AI 必须在人口将满时主动建补给站。
        // 主基地提供 +10 人口上限，故初始 cap 传 0 使最终上限恰为 10。
        let sim = try Phase5TestSupport.makeSimulation(
            initialMinerals: 2500, initialGas: 1000,
            supplyCap: 0, player0Workers: 4)
        XCTAssertTrue(Phase5TestSupport.advance(until: {
            Phase5TestSupport.owned(0, in: $0) { e, _ in
                e.typeKey == "terran_supply_depot"
            }.count >= 1
        }, maxTicks: 2000, in: sim))
        XCTAssertGreaterThanOrEqual(sim.state.economies[0]?.supplyCap ?? 0, 18)
    }

    func testAIResearchesUpgradesOnMediumAndHard() throws {
        let hard = try Phase5TestSupport.makeSimulation(initialMinerals: 2500, initialGas: 1500)
        XCTAssertTrue(Phase5TestSupport.advance(until: {
            ($0.aiState(for: 0)?.stats.upgradesStarted ?? 0) >= 1
        }, maxTicks: 5000, in: hard))
        XCTAssertFalse(hard.state.techState(for: 0).completedTechs.isEmpty)

        let easy = try Phase5TestSupport.makeSimulation(
            aiDifficulty: .easy, initialMinerals: 2500, initialGas: 1500)
        easy.advance(ticks: 1500)
        XCTAssertEqual(easy.aiState(for: 0)?.stats.upgradesStarted, 0)
    }

    func testAIExpandsToDistantMineralNode() throws {
        let hard = try Phase5TestSupport.makeSimulation(initialMinerals: 2500, initialGas: 1500)
        XCTAssertTrue(Phase5TestSupport.advance(until: {
            Phase5TestSupport.owned(0, in: $0) { e, def in
                def.isResourceDropoff
            }.count >= 2
        }, maxTicks: 9000, in: hard))
        XCTAssertGreaterThanOrEqual(hard.aiState(for: 0)?.stats.expansionsPlaced ?? 0, 1)

        let easy = try Phase5TestSupport.makeSimulation(
            aiDifficulty: .easy, initialMinerals: 2500, initialGas: 1500)
        easy.advance(ticks: 1500)
        XCTAssertEqual(easy.aiState(for: 0)?.stats.expansionsPlaced, 0)
    }

    func testAIDefendsBaseWhenEnemyApproaches() throws {
        let sim = try Phase5TestSupport.makeSimulation(
            player1Units: ["terran_marine", "terran_marine", "terran_marine"])
        for i in 0..<3 {
            XCTAssertNotNil(sim.spawnEntity(typeKey: "terran_marine", ownerID: 0,
                                            position: GridPosition(x: 8, y: 4 + i)))
        }
        // 把敌方部队移到 AI 基地附近，触发防守姿态。
        for e in sim.state.entities where e.ownerID == 1 && e.typeKey == "terran_marine" {
            sim.state.setEntityPosition(e.id, to: GridPosition(x: 10, y: 5))
        }
        XCTAssertTrue(Phase5TestSupport.advance(until: {
            ($0.aiState(for: 0)?.stats.defensesTriggered ?? 0) >= 1
        }, maxTicks: 600, in: sim))
        XCTAssertEqual(sim.aiState(for: 0)?.posture, .defense)
        XCTAssertFalse(sim.state.combatOrders.isEmpty)
    }

    func testAILaunchesAttackWithSufficientArmy() throws {
        let sim = try Phase5TestSupport.makeSimulation(initialMinerals: 1000)
        for i in 0..<5 {
            XCTAssertNotNil(sim.spawnEntity(typeKey: "terran_marine", ownerID: 0,
                                            position: GridPosition(x: 9 + i, y: 8)))
        }
        XCTAssertTrue(Phase5TestSupport.advance(until: {
            ($0.aiState(for: 0)?.stats.attacksLaunched ?? 0) >= 1
        }, maxTicks: 300, in: sim))
        XCTAssertEqual(sim.aiState(for: 0)?.posture, .attack)
        XCTAssertGreaterThanOrEqual(sim.aiState(for: 0)?.attackWaveID ?? 0, 1)
        let enemyHP = sim.state.entities
            .filter { $0.ownerID == 1 }
            .compactMap { sim.state.vitals[$0.id]?.hp }
            .reduce(0, +)
        XCTAssertTrue(Phase5TestSupport.advance(until: { s in
            let hp = s.state.entities.filter { $0.ownerID == 1 }
                .compactMap { s.state.vitals[$0.id]?.hp }.reduce(0, +)
            return hp < enemyHP
        }, maxTicks: 1500, in: sim))
    }

    func testAIStateCodableRoundTripAndFingerprint() throws {
        let sim = try Phase5TestSupport.makeSimulation()
        sim.advance(ticks: 400)
        let data = try DeterministicFingerprint.data(of: sim.state)
        let decoded = try JSONDecoder().decode(GameState.self, from: data)
        XCTAssertEqual(decoded.aiStates, sim.state.aiStates)
        XCTAssertEqual(decoded, sim.state)
        XCTAssertEqual(try DeterministicFingerprint.data(of: decoded), data)
    }

    func testAIDeterminismAcrossIdenticalRuns() throws {
        let a = try Phase5TestSupport.makeSimulation(enemyDifficulty: .medium)
        let b = try Phase5TestSupport.makeSimulation(enemyDifficulty: .medium)
        a.advance(ticks: 700)
        b.advance(ticks: 700)
        XCTAssertEqual(a.state, b.state)
        XCTAssertEqual(try DeterministicFingerprint.data(of: a.state),
                       try DeterministicFingerprint.data(of: b.state))
    }
}

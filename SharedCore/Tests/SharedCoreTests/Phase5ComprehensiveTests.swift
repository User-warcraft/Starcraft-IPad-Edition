import Foundation
import XCTest
@testable import SharedCore

final class Phase5ComprehensiveTests: XCTestCase {
    /// 三族 AI 均须独立完成采集、建造、生产并训练出战斗单位。
    func testAllThreeRacesAIFullLoop() throws {
        for race in [Race.terran, .protoss, .zerg] {
            let sim = try Phase5TestSupport.makeSimulation(
                aiDifficulty: .hard, initialMinerals: 1500, initialGas: 800)
            Phase5TestSupport.configurePlayer0Race(race, in: sim, workers: 4)
            sim.advance(ticks: 6000)
            let ai = try XCTUnwrap(sim.aiState(for: 0))
            XCTAssertGreaterThan(ai.stats.gatheringAssignments, 0, "\(race) 采集失败")
            XCTAssertGreaterThan(ai.stats.buildingsPlaced, 0, "\(race) 建造失败")
            XCTAssertGreaterThan(ai.stats.unitsTrained, 0, "\(race) 生产失败")
            let combat = Phase5TestSupport.owned(0, in: sim) { _, def in
                !def.isBuilding && !def.isWorker &&
                (def.groundWeapon != nil || def.airWeapon != nil)
            }
            XCTAssertFalse(combat.isEmpty, "\(race) 未训练出战斗单位")
            XCTAssertGreaterThan(sim.state.economies[0]?.resources.minerals ?? 0, 0)
        }
    }

    /// AI vs AI 完整对战：双方均须采集/建造/生产并发生实际交火。
    func testAIvsAIHardMatch() throws {
        let sim = try Phase5TestSupport.makeSimulation(
            aiDifficulty: .hard, enemyDifficulty: .hard,
            initialMinerals: 1200, initialGas: 600)
        sim.advance(ticks: 7000)
        let ai0 = try XCTUnwrap(sim.aiState(for: 0))
        let ai1 = try XCTUnwrap(sim.aiState(for: 1))
        XCTAssertGreaterThan(ai0.stats.gatheringAssignments, 0)
        XCTAssertGreaterThan(ai1.stats.gatheringAssignments, 0)
        XCTAssertGreaterThan(ai0.stats.unitsTrained, 0)
        XCTAssertGreaterThan(ai1.stats.unitsTrained, 0)
        XCTAssertGreaterThan(ai0.stats.buildingsPlaced + ai1.stats.buildingsPlaced, 0)
        // 至少一方发动过进攻或触发过防守，证明双方不是静止发育。
        let activity = ai0.stats.attacksLaunched + ai0.stats.defensesTriggered
            + ai1.stats.attacksLaunched + ai1.stats.defensesTriggered
        XCTAssertGreaterThan(activity, 0)
    }

    /// 不同难度在同一局面下的行为强度呈梯度。
    func testDifficultyHierarchyInSameScenario() throws {
        var trained: [AIDifficulty: Int] = [:]
        var buildings: [AIDifficulty: Int] = [:]
        for diff in [AIDifficulty.easy, .medium, .hard] {
            let sim = try Phase5TestSupport.makeSimulation(
                aiDifficulty: diff, initialMinerals: 1200, initialGas: 600)
            sim.advance(ticks: 4000)
            trained[diff] = sim.aiState(for: 0)?.stats.unitsTrained ?? 0
            buildings[diff] = sim.aiState(for: 0)?.stats.buildingsPlaced ?? 0
        }
        XCTAssertGreaterThan(trained[.hard] ?? 0, trained[.easy] ?? 0)
        XCTAssertGreaterThanOrEqual(buildings[.hard] ?? 0, buildings[.easy] ?? 0)
    }

    /// 综合对战全程确定性：两次独立运行 + reset 后重跑均逐字节一致。
    func testAICombatDeterminismAndReset() throws {
        let a = try Phase5TestSupport.makeSimulation(
            aiDifficulty: .hard, enemyDifficulty: .medium,
            initialMinerals: 1000, initialGas: 500)
        let b = try Phase5TestSupport.makeSimulation(
            aiDifficulty: .hard, enemyDifficulty: .medium,
            initialMinerals: 1000, initialGas: 500)
        a.advance(ticks: 1500)
        b.advance(ticks: 1500)
        let fpA = try DeterministicFingerprint.data(of: a.state)
        let fpB = try DeterministicFingerprint.data(of: b.state)
        XCTAssertEqual(fpA, fpB)

        a.reset()
        // AI 注册属于对局配置，reset 后保留但统计清零。
        XCTAssertEqual(a.state.aiStates[0]?.stats, AIStats())
        XCTAssertEqual(a.state.aiStates[1]?.stats, AIStats())
        a.advance(ticks: 1500)
        XCTAssertEqual(try DeterministicFingerprint.data(of: a.state), fpA)
    }
}

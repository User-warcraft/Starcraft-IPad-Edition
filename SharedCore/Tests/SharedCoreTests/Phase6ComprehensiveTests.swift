import Foundation
import XCTest
@testable import SharedCore

final class Phase6ComprehensiveTests: XCTestCase {

    func testCampaignLoadsAllLevelsAndRejectsInvalid() throws {
        let campaign = try Phase6TestSupport.loadCampaign()
        XCTAssertEqual(campaign.id, "test_campaign")
        XCTAssertEqual(campaign.levels.count, 3)
        XCTAssertEqual(campaign.levels.map { $0.id },
                       ["mission_01", "mission_02", "mission_03"])
        XCTAssertTrue(campaign.levels.allSatisfy { $0.fogEnabled })

        // 篡改引用不存在的任务目标 → 明确拒绝。
        let url = Phase6TestSupport.dataRoot
            .appendingPathComponent("campaigns/test_campaign.json")
        let raw = try Data(contentsOf: url)
        var obj = try XCTUnwrap(JSONSerialization.jsonObject(with: raw) as? [String: Any])
        var levels = try XCTUnwrap(obj["levels"] as? [[String: Any]])
        var l0 = levels[0]
        var scenario = try XCTUnwrap(l0["scenario"] as? [String: Any])
        var triggers = try XCTUnwrap(scenario["triggers"] as? [[String: Any]])
        var t0 = triggers[0]
        t0["actions"] = [["type": "completeObjective", "id": "missing_objective"]]
        triggers[0] = t0
        scenario["triggers"] = triggers
        l0["scenario"] = scenario
        levels[0] = l0
        obj["levels"] = levels
        let badData = try JSONSerialization.data(withJSONObject: obj)
        XCTAssertThrowsError(try CampaignLoader.loadCampaign(
            from: badData, dataRoot: Phase6TestSupport.dataRoot,
            catalog: try Phase6TestSupport.catalog())) { error in
            guard case CampaignError.unknownReference = error else {
                return XCTFail("期望 unknownReference，实际 \(error)")
            }
        }
    }

    func testMission01EndToEnd() throws {
        let runner = try Phase6TestSupport.makeRunner()
        let sim = try runner.startLevel(index: 0)
        sim.advance(ticks: 1)
        XCTAssertTrue(sim.state.fogEnabled)
        XCTAssertEqual(sim.state.resourceNodes.count, 9)
        XCTAssertEqual(sim.state.scenarioState?.flagValue("briefing"), 1)
        XCTAssertEqual(sim.state.scenarioState?.flagValue("reinforced"), 1)
        XCTAssertTrue(Phase6TestSupport.advance(until: {
            $0.state.scenarioState?.status == .victory
        }, maxTicks: 1200, in: sim))

        let sc = try XCTUnwrap(sim.state.scenarioState)
        XCTAssertEqual(sc.objectiveState("obj_gather")?.status, .completed)
        XCTAssertEqual(sc.objectiveState("obj_survive")?.status, .completed)
        XCTAssertEqual(sc.flagValue("halfway"), 1)
        XCTAssertGreaterThanOrEqual(sc.messages.filter { $0.text == "周期状态播报" }.count, 2)
        XCTAssertTrue(sim.isPositionVisible(GridPosition(x: 2, y: 2), to: 0))
        XCTAssertFalse(sim.isPositionExplored(GridPosition(x: 15, y: 12), to: 0))
    }

    func testMission02EndToEnd() throws {
        let runner = try Phase6TestSupport.makeRunner()
        let sim = try runner.startLevel(index: 1)
        sim.advance(ticks: 1)
        let sc0 = try XCTUnwrap(sim.state.scenarioState)
        XCTAssertEqual(sc0.flagValue("briefing"), nil)
        // onStart 的 revealRegion 解锁敌方高地已探索格。
        XCTAssertTrue(sim.isPositionExplored(GridPosition(x: 14, y: 4), to: 0))
        XCTAssertFalse(sim.isPositionVisible(GridPosition(x: 14, y: 4), to: 0))

        // 将 3 名陆战队员移入中路触发区。
        let marines = sim.state.entities
            .filter { $0.ownerID == 0 && $0.typeKey == "terran_marine" }
            .sorted { $0.id < $1.id }
        XCTAssertEqual(marines.count, 3)
        for (i, m) in marines.enumerated() {
            sim.state.setEntityPosition(m.id, to: GridPosition(x: 8 + i, y: 10))
        }
        XCTAssertTrue(Phase6TestSupport.advance(until: {
            $0.state.scenarioState?.flagValue("assault") == 1
        }, maxTicks: 10, in: sim))
        XCTAssertTrue(Phase6TestSupport.advance(until: {
            $0.state.scenarioState?.objectiveState("obj_reach_mid")?.status == .completed
        }, maxTicks: 10, in: sim))
        XCTAssertTrue(Phase6TestSupport.advance(until: {
            $0.state.scenarioState?.triggerState("trig_assault_reinforce").firedCount == 1
        }, maxTicks: 30, in: sim))
        XCTAssertEqual(sim.state.scenarioState?.flagValue("enemy_hq_destroyed"), nil)

        // 摧毁敌方全部实体（含主基地）→ 触发死亡事件与胜利目标。
        for e in sim.state.entities.filter({ $0.ownerID == 1 }) {
            sim.state.vitals[e.id]?.hp = 0
            sim.state.vitals[e.id]?.isAlive = false
        }
        sim.advance(ticks: 1)
        let sc = try XCTUnwrap(sim.state.scenarioState)
        XCTAssertEqual(sc.flagValue("enemy_hq_destroyed"), 1)
        XCTAssertEqual(sc.objectiveState("obj_destroy_outpost")?.status, .completed)
        XCTAssertEqual(sc.status, .victory)
    }

    func testMission03WithAIAndSaveRestore() throws {
        let runner = try Phase6TestSupport.makeRunner()
        let sim = try runner.startLevel(index: 2)
        XCTAssertNotNil(sim.aiState(for: 1))
        sim.advance(ticks: 120)

        let url = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("phase6_campaign_\(UUID().uuidString).save")
        try runner.saveCurrent(to: url)
        let restored = try runner.restore(from: url)
        try? FileManager.default.removeItem(at: url)

        XCTAssertEqual(restored.state, sim.state)
        XCTAssertEqual(runner.currentLevelIndex, 2)
        XCTAssertEqual(try DeterministicFingerprint.data(of: restored.state),
                       try DeterministicFingerprint.data(of: sim.state))
        restored.advance(ticks: 80)
        sim.advance(ticks: 80)
        XCTAssertEqual(try DeterministicFingerprint.data(of: restored.state),
                       try DeterministicFingerprint.data(of: sim.state))
    }

    func testPhase6DeterminismAndCodableRoundTrip() throws {
        let runnerA = try Phase6TestSupport.makeRunner()
        let runnerB = try Phase6TestSupport.makeRunner()
        let a = try runnerA.startLevel(index: 0)
        let b = try runnerB.startLevel(index: 0)
        a.advance(ticks: 200)
        b.advance(ticks: 200)
        XCTAssertEqual(try DeterministicFingerprint.data(of: a.state),
                       try DeterministicFingerprint.data(of: b.state))

        let data = try DeterministicFingerprint.data(of: a.state)
        let decoded = try JSONDecoder().decode(GameState.self, from: data)
        XCTAssertEqual(decoded, a.state)
        XCTAssertEqual(try DeterministicFingerprint.data(of: decoded), data)

        a.reset()
        XCTAssertEqual(a.state.tick, 0)
        XCTAssertEqual(a.state.scenarioState?.status, .running)
        a.advance(ticks: 200)
        XCTAssertEqual(try DeterministicFingerprint.data(of: a.state), data)
    }
}

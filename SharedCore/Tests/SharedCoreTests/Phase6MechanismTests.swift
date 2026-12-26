import Foundation
import XCTest
@testable import SharedCore

final class Phase6MechanismTests: XCTestCase {

    // MARK: - 战争迷雾

    func testFogVisibleAndExploredCells() throws {
        let sim = try Phase6TestSupport.makeFogSimulation()
        let myID = sim.state.entities.first { $0.ownerID == 0 }!.id
        let enemyID = sim.state.entities.first { $0.ownerID == 1 }!.id

        // terran_marine sight = 7；曼哈顿半径视野。
        XCTAssertTrue(sim.isPositionVisible(GridPosition(x: 2, y: 2), to: 0))
        XCTAssertTrue(sim.isPositionVisible(GridPosition(x: 9, y: 2), to: 0))
        XCTAssertFalse(sim.isPositionVisible(GridPosition(x: 10, y: 2), to: 0))
        XCTAssertFalse(sim.isEntityVisible(enemyID, to: 0))
        XCTAssertTrue(sim.isEntityVisible(myID, to: 0))
        XCTAssertTrue(sim.isEntityVisible(enemyID, to: 1))

        // 移动后旧位置仍为已探索但不再可见，新位置进入视野。
        sim.state.setEntityPosition(myID, to: GridPosition(x: 12, y: 2))
        sim.advance(ticks: 1)
        XCTAssertFalse(sim.isPositionVisible(GridPosition(x: 2, y: 2), to: 0))
        XCTAssertTrue(sim.isPositionExplored(GridPosition(x: 2, y: 2), to: 0))
        XCTAssertTrue(sim.isPositionVisible(GridPosition(x: 12, y: 2), to: 0))
    }

    func testFogHighGroundSightBonus() throws {
        let cat = try Phase6TestSupport.catalog()
        func makeSim(highGround: Bool) throws -> Simulation {
            var cells = [TerrainType](repeating: .plain, count: 20 * 16)
            if highGround { cells[2 * 20 + 2] = .highGround }
            let grid = try GridMap(width: 20, height: 16, cells: cells)
            let rules = MapRules(highGroundSightBonus: 1)
            let state = GameState(players: [Player(id: 0, name: "P0")],
                                  map: grid, mapRules: rules, fogEnabled: true)
            let sim = Simulation(config: GameConfiguration(tickHz: 30,
                                                           mapWidth: 20, mapHeight: 16),
                                 initialState: state, catalog: cat, mapRules: rules)
            _ = sim.spawnEntity(typeKey: "terran_marine", ownerID: 0,
                                position: GridPosition(x: 2, y: 2))
            sim.advance(ticks: 1)
            return sim
        }
        let plain = try makeSim(highGround: false)
        let high = try makeSim(highGround: true)
        XCTAssertFalse(plain.isPositionVisible(GridPosition(x: 10, y: 2), to: 0))
        XCTAssertTrue(high.isPositionVisible(GridPosition(x: 10, y: 2), to: 0))
        XCTAssertFalse(high.isPositionVisible(GridPosition(x: 11, y: 2), to: 0))
    }

    func testFogRevealRegionAction() throws {
        let def = ScenarioDefinition(
            id: "reveal", name: "reveal",
            triggers: [TriggerDefinition(
                id: "t1", event: .onStart,
                actions: [.revealRegion(playerID: 0,
                                        region: MapRegion(minX: 10, minY: 10,
                                                          maxX: 12, maxY: 12))])])
        let sim = try Phase6TestSupport.makeScenarioSimulation(definition: def)
        sim.advance(ticks: 1)
        XCTAssertTrue(sim.isPositionExplored(GridPosition(x: 11, y: 11), to: 0))
        XCTAssertFalse(sim.isPositionVisible(GridPosition(x: 11, y: 11), to: 0))
        XCTAssertFalse(sim.isPositionExplored(GridPosition(x: 11, y: 11), to: 1))
    }

    // MARK: - 自定义地图元数据

    func testMapMetadataLoadingAndValidation() throws {
        let url = Phase6TestSupport.dataRoot
            .appendingPathComponent("maps/test_map_06_mission01.json")
        let loaded = try MapLoader.loadMap(from: url)
        XCTAssertEqual(loaded.name, "test_map_06_mission01")
        XCTAssertEqual(loaded.metadata.spawns.count, 2)
        XCTAssertEqual(loaded.metadata.spawn(for: 0)?.position, GridPosition(x: 1, y: 1))
        XCTAssertEqual(loaded.metadata.resources.count, 9)
        XCTAssertTrue(loaded.metadata.resources.contains {
            $0.kind == .mineral && $0.position == GridPosition(x: 6, y: 2)
        })

        let bad = """
        {"name":"bad","width":5,"height":5,"metadata":
          {"spawns":[{"playerID":0,"x":99,"y":0}]}}
        """.data(using: .utf8)!
        XCTAssertThrowsError(try MapLoader.loadMap(from: bad)) { error in
            guard case DataError.validationFailed = error else {
                return XCTFail("期望 validationFailed，实际 \(error)")
            }
        }
    }

    // MARK: - 触发器

    func testTriggerOnStartAndFlags() throws {
        let def = ScenarioDefinition(
            id: "start", name: "start",
            triggers: [TriggerDefinition(
                id: "t_start", event: .onStart,
                actions: [.setFlag(key: "intro", value: 1),
                          .message(text: "hello"),
                          .spawnUnit(typeKey: "terran_marine", ownerID: 0,
                                     position: GridPosition(x: 8, y: 8))])])
        let sim = try Phase6TestSupport.makeScenarioSimulation(definition: def)
        sim.advance(ticks: 1)
        let sc = try XCTUnwrap(sim.state.scenarioState)
        XCTAssertEqual(sc.flagValue("intro"), 1)
        XCTAssertTrue(sc.messages.contains { $0.text == "hello" })
        XCTAssertTrue(sim.state.entities.contains {
            $0.typeKey == "terran_marine" && $0.position == GridPosition(x: 8, y: 8)
        })
        XCTAssertEqual(sc.triggerState("t_start").firedCount, 1)
        sim.advance(ticks: 30)
        XCTAssertEqual(sim.state.scenarioState?.triggerState("t_start").firedCount, 1)
    }

    func testTriggerOnTickPeriodic() throws {
        let def = ScenarioDefinition(
            id: "periodic", name: "periodic",
            triggers: [TriggerDefinition(
                id: "t_ping", once: false,
                event: .onTick(intervalTicks: 10, offsetTicks: 10),
                actions: [.message(text: "ping")])])
        let sim = try Phase6TestSupport.makeScenarioSimulation(definition: def)
        sim.advance(ticks: 35)
        let sc = try XCTUnwrap(sim.state.scenarioState)
        XCTAssertEqual(sc.triggerState("t_ping").firedCount, 3)
        XCTAssertEqual(sc.messages.filter { $0.text == "ping" }.count, 3)
    }

    func testTriggerEnteredRegionAndUnitFilter() throws {
        let def = ScenarioDefinition(
            id: "region", name: "region",
            triggers: [TriggerDefinition(
                id: "t_gate",
                event: .unitEnteredRegion(
                    playerID: 0,
                    region: MapRegion(minX: 8, minY: 8, maxX: 10, maxY: 10),
                    filter: TriggerUnitFilter(includeBuildings: false)),
                actions: [.setFlag(key: "gate", value: 1),
                          .message(text: "entered")])])
        let sim = try Phase6TestSupport.makeScenarioSimulation(definition: def)
        let marine = try XCTUnwrap(sim.spawnEntity(typeKey: "terran_marine",
                                                   ownerID: 0,
                                                   position: GridPosition(x: 2, y: 2)))
        sim.advance(ticks: 1)
        XCTAssertNil(sim.state.scenarioState?.flagValue("gate"))

        sim.state.setEntityPosition(marine, to: GridPosition(x: 9, y: 9))
        sim.advance(ticks: 1)
        XCTAssertEqual(sim.state.scenarioState?.flagValue("gate"), 1)
        XCTAssertEqual(sim.state.scenarioState?.triggerState("t_gate").enteredUnitIDs,
                       [marine])

        // 仍在区域内移动不会重复触发。
        sim.state.setEntityPosition(marine, to: GridPosition(x: 9, y: 10))
        sim.advance(ticks: 1)
        XCTAssertEqual(sim.state.scenarioState?.triggerState("t_gate").firedCount, 1)
    }

    func testTriggerUnitDestroyedAndResourcesReached() throws {
        let def = ScenarioDefinition(
            id: "events", name: "events",
            triggers: [
                TriggerDefinition(
                    id: "t_kill",
                    event: .unitDestroyed(ownerID: 1, typeKey: "terran_marine"),
                    actions: [.setFlag(key: "killed", value: 1)]),
                TriggerDefinition(
                    id: "t_rich",
                    event: .resourcesReached(playerID: 0, minerals: 500, gas: nil),
                    actions: [.setFlag(key: "rich", value: 1)])
            ])
        let sim = try Phase6TestSupport.makeScenarioSimulation(
            definition: def,
            initialResources: [0: Resources(minerals: 500, gas: 0)])
        let enemy = try XCTUnwrap(sim.spawnEntity(typeKey: "terran_marine",
                                                  ownerID: 1,
                                                  position: GridPosition(x: 15, y: 12)))
        sim.state.vitals[enemy]?.hp = 0
        sim.state.vitals[enemy]?.isAlive = false
        sim.advance(ticks: 1)
        let sc = try XCTUnwrap(sim.state.scenarioState)
        XCTAssertEqual(sc.flagValue("killed"), 1)
        XCTAssertEqual(sc.flagValue("rich"), 1)
        XCTAssertEqual(sc.destroyedCount(playerID: 1, typeKey: "terran_marine"), 1)
    }

    func testTriggerConditionsGating() throws {
        let def = ScenarioDefinition(
            id: "cond", name: "cond",
            triggers: [TriggerDefinition(
                id: "t_armed", once: false,
                event: .onTick(intervalTicks: 5, offsetTicks: 5),
                conditions: [.flagEquals(key: "armed", value: 1),
                             .timeAtLeast(ticks: 10)],
                actions: [.message(text: "fired"),
                          .setFlag(key: "armed", value: 0)])])
        let sim = try Phase6TestSupport.makeScenarioSimulation(definition: def)
        sim.advance(ticks: 10)
        XCTAssertEqual(sim.state.scenarioState?.triggerState("t_armed").firedCount, 0)
        sim.state.scenarioState?.setFlag("armed", value: 1)
        sim.advance(ticks: 5)
        XCTAssertEqual(sim.state.scenarioState?.triggerState("t_armed").firedCount, 1)
        XCTAssertEqual(sim.state.scenarioState?.flagValue("armed"), 0)
        sim.advance(ticks: 10)
        XCTAssertEqual(sim.state.scenarioState?.triggerState("t_armed").firedCount, 1)
    }

    // MARK: - 任务目标

    func testObjectiveCollectAndSurviveVictory() throws {
        let def = ScenarioDefinition(
            id: "obj1", name: "obj1",
            objectives: [
                ObjectiveDefinition(id: "gather", title: "采集",
                                    kind: .collectResources(playerID: 0,
                                                            minerals: 400, gas: nil)),
                ObjectiveDefinition(id: "survive", title: "存活",
                                    kind: .surviveTicks(ticks: 20))
            ],
            victoryMessage: "WIN")
        let sim = try Phase6TestSupport.makeScenarioSimulation(
            definition: def,
            initialResources: [0: Resources(minerals: 400, gas: 0)])
        sim.advance(ticks: 1)
        XCTAssertEqual(sim.state.scenarioState?.objectiveState("gather")?.status, .completed)
        XCTAssertEqual(sim.state.scenarioState?.status, .running)
        sim.advance(ticks: 20)
        XCTAssertEqual(sim.state.scenarioState?.objectiveState("survive")?.status, .completed)
        XCTAssertEqual(sim.state.scenarioState?.status, .victory)
        XCTAssertTrue(sim.state.scenarioState?.messages.contains { $0.text == "WIN" } ?? false)
    }

    func testObjectiveDestroyAllAndControlRegion() throws {
        let region = MapRegion(minX: 8, minY: 8, maxX: 10, maxY: 10)
        let def = ScenarioDefinition(
            id: "obj2", name: "obj2",
            objectives: [
                ObjectiveDefinition(id: "clear", title: "清场",
                                    kind: .destroyAllOf(playerID: 1)),
                ObjectiveDefinition(id: "hold", title: "控制",
                                    kind: .controlRegion(playerID: 0, region: region,
                                                         holdTicks: 3),
                                    isRequired: false)
            ])
        let sim = try Phase6TestSupport.makeScenarioSimulation(definition: def)
        let enemy = try XCTUnwrap(sim.spawnEntity(typeKey: "terran_marine",
                                                  ownerID: 1,
                                                  position: GridPosition(x: 15, y: 15)))
        let own = try XCTUnwrap(sim.spawnEntity(typeKey: "terran_marine",
                                                ownerID: 0,
                                                position: GridPosition(x: 9, y: 9)))
        _ = own
        sim.advance(ticks: 3)
        XCTAssertEqual(sim.state.scenarioState?.objectiveState("hold")?.status, .completed)
        XCTAssertEqual(sim.state.scenarioState?.status, .running)

        sim.state.vitals[enemy]?.hp = 0
        sim.state.vitals[enemy]?.isAlive = false
        sim.advance(ticks: 1)
        XCTAssertEqual(sim.state.scenarioState?.objectiveState("clear")?.status, .completed)
        XCTAssertEqual(sim.state.scenarioState?.status, .victory)
        XCTAssertEqual(sim.state.scenarioState?.destroyedCount(playerID: 1,
                                                               typeKey: "terran_marine"), 1)
    }

    // MARK: - 存档

    func testSaveEncodeDecodeRoundTripAndValidation() throws {
        let def = ScenarioDefinition(id: "save", name: "save",
                                     triggers: [TriggerDefinition(
                                        id: "t0", event: .onStart,
                                        actions: [.setFlag(key: "ok", value: 7)])])
        let sim = try Phase6TestSupport.makeScenarioSimulation(definition: def)
        sim.advance(ticks: 5)
        let file = SaveFile(campaignID: "test_campaign", levelIndex: 0,
                            state: sim.state)
        let data = try SaveSystem.encode(file)
        let decoded = try SaveSystem.decode(data)
        XCTAssertEqual(decoded, file)
        XCTAssertEqual(try SaveSystem.encode(decoded), data)

        let url = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("phase6_roundtrip_\(UUID().uuidString).save")
        try SaveSystem.save(file, to: url)
        let loaded = try SaveSystem.load(from: url)
        XCTAssertEqual(loaded.state, sim.state)
        try? FileManager.default.removeItem(at: url)

        let badVersion = """
        {"formatVersion":99,"campaignID":null,"levelIndex":0,"state":{}}
        """.data(using: .utf8)!
        XCTAssertThrowsError(try SaveSystem.decode(badVersion)) { error in
            guard case SaveError.unsupportedVersion(99) = error else {
                return XCTFail("期望 unsupportedVersion，实际 \(error)")
            }
        }
        var noScenario = sim.state
        noScenario.scenarioState = nil
        let badSnapshot = SaveFile(campaignID: "test_campaign", levelIndex: 0,
                                   state: noScenario)
        XCTAssertThrowsError(try SaveSystem.encode(badSnapshot)) { error in
            guard case SaveError.invalidSnapshot = error else {
                return XCTFail("期望 invalidSnapshot，实际 \(error)")
            }
        }
    }
}

import XCTest
import Foundation
@testable import SharedCore

final class Phase8MechanismTests: XCTestCase {
    /// R-20：空间哈希与线性占格查询完全等价，且在大批量查询下显著更快。
    func testOccupancyIndexEquivalenceAndSpeedup() {
        let map = GridMap(width: 80, height: 80, defaultTerrain: .plain)
        var placements: [EntityPlacement] = []
        var id: EntityID = 1
        for y in stride(from: 2, to: 76, by: 6) {
            for x in stride(from: 2, to: 76, by: 6) {
                placements.append(EntityPlacement(
                    entityID: id, origin: GridPosition(x: x, y: y),
                    footprint: Footprint(width: 3, height: 3)))
                id += 1
            }
        }
        XCTAssertGreaterThan(placements.count, 150)
        let index = OccupancyIndex(placements)
        var queries: [EntityPlacement] = []
        for i in 0..<500 {
            let x = 2 + (i * 7) % 70
            let y = 2 + (i * 11) % 70
            queries.append(EntityPlacement(
                entityID: 100_000 + UInt64(i),
                origin: GridPosition(x: x, y: y),
                footprint: Footprint(width: 2, height: 2)))
        }

        let t0 = Date()
        let linear = queries.map { SpatialSystem.collides($0, with: placements, in: map) }
        let linearTime = Date().timeIntervalSince(t0)
        let t1 = Date()
        let hashed = queries.map { SpatialSystem.collides($0, index: index, in: map) }
        let hashedTime = Date().timeIntervalSince(t1)
        XCTAssertEqual(linear, hashed)
        XCTAssertEqual(index.placementCount, placements.count)
        XCTAssertFalse(index.blockedCells.isEmpty)
        print(String(format: "[PERF] occupancy: linear=%.4fs index=%.4fs (queries=%d, placements=%d)",
                     linearTime, hashedTime, queries.count, placements.count))
        XCTAssertLessThan(hashedTime, linearTime,
                          "空间哈希应不慢于线性扫描（linear=\(linearTime), index=\(hashedTime)）")
    }

    /// R-20：同 tick 多个建造指令不得因预分配 ID 而重叠占位。
    func testPendingBuildingsPreventSameTickOverlap() throws {
        let cat = try Phase6TestSupport.catalog()
        let map = GridMap(width: 30, height: 30, defaultTerrain: .plain)
        let state = GameState(players: [Player(id: 0, name: "P0")], map: map,
                              economies: [0: PlayerEconomy(playerID: 0,
                                                           resources: Resources(minerals: 1000, gas: 0),
                                                           supplyCap: 30)])
        let sim = Simulation(config: GameConfiguration(tickHz: 30, mapWidth: 30, mapHeight: 30),
                             initialState: state, catalog: cat)
        guard let worker = sim.spawnEntity(typeKey: "terran_scv", ownerID: 0,
                                           position: GridPosition(x: 3, y: 3)) else {
            return XCTFail("worker spawn failed")
        }
        let first = sim.issueBuild(typeKey: "terran_supply_depot",
                                   at: GridPosition(x: 6, y: 6), builderID: worker)
        XCTAssertEqual(first, .issued)
        let second = sim.issueBuild(typeKey: "terran_supply_depot",
                                    at: GridPosition(x: 7, y: 6), builderID: worker)
        XCTAssertEqual(second, .occupied)
        let third = sim.issueBuild(typeKey: "terran_supply_depot",
                                   at: GridPosition(x: 9, y: 6), builderID: worker)
        XCTAssertEqual(third, .issued)
    }

    /// R-26：迷雾开启时，AI 仅对可见敌人触发防守/进攻决策。
    func testAIFogOfWarInformationMasking() throws {
        func makeScenario(fog: Bool) throws -> Simulation {
            let cat = try Phase6TestSupport.catalog()
            let map = GridMap(width: 28, height: 20, defaultTerrain: .plain)
            let state = GameState(players: [Player(id: 0, name: "AI"), Player(id: 1, name: "Enemy")],
                                  map: map, fogEnabled: fog)
            let sim = Simulation(config: GameConfiguration(tickHz: 30, mapWidth: 28, mapHeight: 20),
                                 initialState: state, catalog: cat)
            sim.configureEconomy(playerID: 0, resources: Resources(minerals: 800, gas: 200),
                                 supplyCap: 40)
            _ = sim.spawnEntity(typeKey: "terran_command_center", ownerID: 0,
                                position: GridPosition(x: 3, y: 3))
            for p in [GridPosition(x: 2, y: 3), GridPosition(x: 2, y: 4),
                      GridPosition(x: 2, y: 5), GridPosition(x: 2, y: 6)] {
                _ = sim.spawnEntity(typeKey: "terran_scv", ownerID: 0, position: p)
            }
            for i in 0..<6 {
                _ = sim.spawnEntity(typeKey: "terran_marine", ownerID: 0,
                                    position: GridPosition(x: 7 + i, y: 7))
            }
            _ = sim.addResourceNode(kind: .mineral, position: GridPosition(x: 9, y: 3),
                                    remaining: 3000)
            _ = sim.spawnEntity(typeKey: "terran_marine", ownerID: 1,
                                position: GridPosition(x: 22, y: 16))
            sim.enableAI(playerID: 0, difficulty: .hard)
            sim.refreshVisibility()
            return sim
        }

        let fogSim = try makeScenario(fog: true)
        fogSim.advance(ticks: 120)
        let before = fogSim.state.aiStates[0]?.stats ?? AIStats()
        XCTAssertEqual(before.defensesTriggered, 0, "迷雾遮蔽下 AI 不应发现远处敌人")
        XCTAssertEqual(before.attacksLaunched, 0, "迷雾遮蔽下 AI 不应发起进攻")

        // 在敌人附近布置己方建筑与视野单位，使敌人可见。
        _ = fogSim.spawnEntity(typeKey: "terran_command_center", ownerID: 0,
                               position: GridPosition(x: 18, y: 13))
        _ = fogSim.spawnEntity(typeKey: "terran_marine", ownerID: 0,
                               position: GridPosition(x: 17, y: 13))
        fogSim.advance(ticks: 120)
        let after = fogSim.state.aiStates[0]?.stats ?? AIStats()
        XCTAssertGreaterThan(after.defensesTriggered, 0, "敌人进入视野后 AI 应触发防守")

        // 无迷雾对照：AI 仍按 Phase 5 行为工作。
        let openSim = try makeScenario(fog: false)
        openSim.advance(ticks: 60)
        XCTAssertNotNil(openSim.state.aiStates[0])
    }

    /// 损坏存档、非法 JSON 与不支持版本的异常恢复。
    func testCorruptedSaveRecovery() throws {
        let map = GridMap(width: 10, height: 10, defaultTerrain: .plain)
        let state = GameState(players: [Player(id: 0, name: "P0")], map: map)
        let valid = SaveFile(state: state)
        let data = try SaveSystem.encode(valid)
        XCTAssertEqual(try SaveSystem.decode(data), valid)

        XCTAssertThrowsError(try SaveSystem.decode(Data("not json".utf8)))
        var future = data
        // 替换 formatVersion 字段为不支持的版本号。
        let str = String(data: data, encoding: .utf8)!
            .replacingOccurrences(of: "\"formatVersion\":1", with: "\"formatVersion\":99")
        future = Data(str.utf8)
        XCTAssertThrowsError(try SaveSystem.decode(future)) { error in
            XCTAssertEqual(error as? SaveError, .unsupportedVersion(99))
        }
        let empty = SaveFile(state: GameState(players: []))
        XCTAssertThrowsError(try SaveSystem.encode(empty))
    }
}

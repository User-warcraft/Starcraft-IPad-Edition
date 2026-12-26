import Foundation
import XCTest
@testable import SharedCore

enum Phase6TestSupport {
    static let dataRoot: URL = {
        let file = URL(fileURLWithPath: #filePath)
        return file.deletingLastPathComponent()      // SharedCoreTests
            .deletingLastPathComponent()             // Tests
            .deletingLastPathComponent()             // SharedCore
            .deletingLastPathComponent()             // project root
            .appendingPathComponent("Data", isDirectory: true)
    }()

    static func catalog() throws -> ContentCatalog {
        return try Phase3TestSupport.allRacesCatalog()
    }

    static func loadCampaign() throws -> CampaignDefinition {
        let url = dataRoot.appendingPathComponent("campaigns/test_campaign.json")
        return try CampaignLoader.loadCampaign(from: url, dataRoot: dataRoot,
                                                catalog: try catalog())
    }

    static func makeRunner() throws -> CampaignRunner {
        return CampaignRunner(campaign: try loadCampaign(),
                              catalog: try catalog(),
                              dataRoot: dataRoot)
    }

    /// 简易迷雾测试场：20x16 全平地、玩家 0 在 (2,2)、玩家 1 在 (15,12)，启用迷雾。
    static func makeFogSimulation(sight: Int = 4) throws -> Simulation {
        let cat = try catalog()
        let map = GridMap(width: 20, height: 16, tileWorldSize: 1.0, defaultTerrain: .plain)
        let state = GameState(
            players: [Player(id: 0, name: "P0"), Player(id: 1, name: "P1")],
            map: map, fogEnabled: true)
        let sim = Simulation(
            config: GameConfiguration(tickHz: 30, mapWidth: map.width, mapHeight: map.height),
            initialState: state, catalog: cat)
        _ = sim.spawnEntity(typeKey: "terran_marine", ownerID: 0,
                            position: GridPosition(x: 2, y: 2))
        _ = sim.spawnEntity(typeKey: "terran_marine", ownerID: 1,
                            position: GridPosition(x: 15, y: 12))
        sim.advance(ticks: 1)
        return sim
    }

    /// 创建独立场景模拟器（带 fog 与 scenario，便于逐机制测试）。
    static func makeScenarioSimulation(
        definition: ScenarioDefinition,
        map: GridMap? = nil,
        fogEnabled: Bool = true,
        initialResources: [PlayerID: Resources] = [:]
    ) throws -> Simulation {
        let cat = try catalog()
        let grid = map ?? GridMap(width: 20, height: 16, tileWorldSize: 1.0,
                                  defaultTerrain: .plain)
        var economies: [PlayerID: PlayerEconomy] = [:]
        for (pid, res) in initialResources {
            economies[pid] = PlayerEconomy(playerID: pid, resources: res, supplyCap: 100)
        }
        let state = GameState(
            players: [Player(id: 0, name: "Human"), Player(id: 1, name: "Enemy")],
            map: grid, economies: economies, fogEnabled: fogEnabled)
        let sim = Simulation(
            config: GameConfiguration(tickHz: 30, mapWidth: grid.width, mapHeight: grid.height),
            initialState: state, catalog: cat)
        sim.attachScenario(definition, fogEnabled: fogEnabled)
        return sim
    }

    static func advance(until predicate: (Simulation) -> Bool,
                        maxTicks: Int, in sim: Simulation) -> Bool {
        for _ in 0..<maxTicks {
            if predicate(sim) { return true }
            sim.advance(ticks: 1)
        }
        return predicate(sim)
    }
}

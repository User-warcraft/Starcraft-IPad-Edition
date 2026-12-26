import Foundation
import XCTest
@testable import SharedCore

enum Phase5TestSupport {
    static func catalog() throws -> ContentCatalog {
        return try Phase3TestSupport.allRacesCatalog()
    }

    /// 创建 32x24 全平地测试地图，双方基地与矿点固定布局，零随机源。
    static func makeSimulation(
        aiDifficulty: AIDifficulty = .hard,
        enemyDifficulty: AIDifficulty? = nil,
        initialMinerals: Int = 3000,
        initialGas: Int = 1500,
        supplyCap: Int = 200,
        player0Workers: Int = 4,
        player1Units: [String] = []
    ) throws -> Simulation {
        let cat = try catalog()
        let map = GridMap(width: 32, height: 24, tileWorldSize: 1.0, defaultTerrain: .plain)
        let state = GameState(
            players: [Player(id: 0, name: "AI"), Player(id: 1, name: "Enemy")],
            map: map,
            economies: [
                0: PlayerEconomy(playerID: 0,
                                 resources: Resources(minerals: initialMinerals, gas: initialGas),
                                 supplyUsed: 0, supplyCap: supplyCap),
                1: PlayerEconomy(playerID: 1,
                                 resources: Resources(minerals: initialMinerals, gas: initialGas),
                                 supplyUsed: 0, supplyCap: 200)
            ]
        )
        let sim = Simulation(
            config: GameConfiguration(tickHz: 30, mapWidth: map.width, mapHeight: map.height),
            initialState: state, catalog: cat)
        setupBase(playerID: 0, dropoff: "terran_command_center", worker: "terran_scv",
                  origin: GridPosition(x: 3, y: 3), workerCount: player0Workers, in: sim)

        // 玩家 0 矿物、气体与扩张矿点
        for (x, y) in [(1, 3), (1, 4), (1, 5), (1, 6), (0, 4), (0, 5)] {
            sim.addResourceNode(kind: .mineral, position: GridPosition(x: x, y: y),
                                remaining: 5000)
        }
        for (x, y) in [(10, 3), (10, 4)] {
            sim.addResourceNode(kind: .gas, position: GridPosition(x: x, y: y),
                                remaining: 5000)
        }
        sim.addResourceNode(kind: .mineral, position: GridPosition(x: 16, y: 4),
                            remaining: 5000)
        sim.addResourceNode(kind: .mineral, position: GridPosition(x: 16, y: 18),
                            remaining: 5000)

        // 玩家 1 简单基地与矿点
        let enemyRace = Race(rawValue: cat.unit(player1Units.first ?? "terran_marine")?.race.rawValue ?? "terran") ?? .terran
        let enemyDropoff: String
        let enemyWorker: String
        switch enemyRace {
        case .terran: enemyDropoff = "terran_command_center"; enemyWorker = "terran_scv"
        case .protoss: enemyDropoff = "protoss_nexus"; enemyWorker = "protoss_probe"
        case .zerg: enemyDropoff = "zerg_hatchery"; enemyWorker = "zerg_drone"
        }
        setupBase(playerID: 1, dropoff: enemyDropoff, worker: enemyWorker,
                  origin: GridPosition(x: 24, y: 16), workerCount: 2, in: sim)
        for (x, y) in [(30, 16), (30, 17), (31, 16), (31, 17)] {
            sim.addResourceNode(kind: .mineral, position: GridPosition(x: x, y: y),
                                remaining: 5000)
        }
        for (x, y) in [(22, 16), (22, 17)] {
            sim.addResourceNode(kind: .gas, position: GridPosition(x: x, y: y),
                                remaining: 5000)
        }
        for (i, key) in player1Units.enumerated() {
            let pos = GridPosition(x: 20 + (i % 3), y: 12 + i / 3)
            XCTAssertNotNil(sim.spawnEntity(typeKey: key, ownerID: 1, position: pos),
                            "failed to spawn enemy unit \(key)")
        }
        sim.enableAI(playerID: 0, difficulty: aiDifficulty)
        if let enemyDifficulty = enemyDifficulty {
            sim.enableAI(playerID: 1, difficulty: enemyDifficulty)
        }
        sim.captureInitialState()
        return sim
    }

    /// 按指定种族重建玩家 0 基地（用于三族测试）。
    static func configurePlayer0Race(_ race: Race, in sim: Simulation,
                                     workers: Int = 4) {
        let dropoff: String
        let worker: String
        switch race {
        case .terran: dropoff = "terran_command_center"; worker = "terran_scv"
        case .protoss: dropoff = "protoss_nexus"; worker = "protoss_probe"
        case .zerg: dropoff = "zerg_hatchery"; worker = "zerg_drone"
        }
        for entity in sim.state.entities where entity.ownerID == 0 {
            sim.state.removeEntity(entity.id)
        }
        sim.state.economies[0] = PlayerEconomy(
            playerID: 0,
            resources: Resources(
                minerals: sim.state.economies[0]?.resources.minerals ?? 3000,
                gas: sim.state.economies[0]?.resources.gas ?? 1500),
            supplyUsed: 0,
            supplyCap: sim.state.economies[0]?.supplyCap ?? 200)
        setupBase(playerID: 0, dropoff: dropoff, worker: worker,
                  origin: GridPosition(x: 3, y: 3), workerCount: workers, in: sim)
    }

    static func setupBase(playerID: PlayerID, dropoff: String, worker: String,
                          origin: GridPosition, workerCount: Int,
                          in sim: Simulation) {
        let dw = sim.catalog?.unit(dropoff)?.footprint.width ?? 3
        XCTAssertNotNil(sim.spawnEntity(typeKey: dropoff, ownerID: playerID,
                                        position: origin))
        for i in 0..<workerCount {
            let pos = GridPosition(x: origin.x + dw + 1, y: origin.y + i)
            XCTAssertNotNil(sim.spawnEntity(typeKey: worker, ownerID: playerID,
                                            position: pos))
        }
    }

    static func owned(_ playerID: PlayerID, in sim: Simulation,
                      _ predicate: (Entity, UnitDefinition) -> Bool) -> [Entity] {
        guard let catalog = sim.catalog else { return [] }
        return sim.state.entities
            .filter { $0.ownerID == playerID }
            .sorted { $0.id < $1.id }
            .filter { entity in
                guard let def = catalog.unit(entity.typeKey) else { return false }
                return predicate(entity, def)
            }
    }

    static func advance(until condition: (Simulation) -> Bool,
                        maxTicks: Int = 4000, in sim: Simulation) -> Bool {
        for _ in 0..<maxTicks {
            if condition(sim) { return true }
            sim.stepOneTick()
        }
        return condition(sim)
    }
}

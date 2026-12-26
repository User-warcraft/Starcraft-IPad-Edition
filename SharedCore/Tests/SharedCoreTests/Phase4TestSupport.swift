import Foundation
import XCTest
@testable import SharedCore

enum Phase4TestSupport {
    static let mapURL = TestPaths.map("test_map_04.json")

    static func catalog() throws -> ContentCatalog {
        return try Phase3TestSupport.allRacesCatalog()
    }

    static func loadedMap() throws -> LoadedMap {
        return try MapLoader.loadMap(from: mapURL)
    }

    static func makeSimulation(
        rules: MapRules? = nil,
        extraPlayers: [Player] = [],
        extraEconomies: [PlayerEconomy] = []
    ) throws -> Simulation {
        let cat = try catalog()
        let loaded = try loadedMap()
        var economies: [PlayerID: PlayerEconomy] = [
            0: PlayerEconomy(playerID: 0,
                             resources: Resources(minerals: 50000, gas: 50000),
                             supplyUsed: 0, supplyCap: 200)
        ]
        for e in extraEconomies { economies[e.playerID] = e }
        for p in extraPlayers where economies[p.id] == nil {
            economies[p.id] = PlayerEconomy(playerID: p.id, supplyUsed: 0, supplyCap: 200)
        }
        let state = GameState(players: [Player(id: 0, name: "Terran")] + extraPlayers,
                              map: loaded.grid,
                              economies: economies,
                              mapRules: rules ?? loaded.rules)
        return Simulation(config: GameConfiguration(tickHz: 30,
                                                    mapWidth: loaded.grid.width,
                                                    mapHeight: loaded.grid.height),
                          initialState: state, catalog: cat)
    }

    static func completeTechs(_ keys: [String], for playerID: PlayerID, in sim: Simulation) {
        var tech = sim.state.techState(for: playerID)
        for key in keys { tech.completeTech(key) }
        sim.state.techStates[playerID] = tech
    }

    /// 推进直到条件满足或达到最大 tick；返回是否达成。
    static func advance(until condition: (Simulation) -> Bool,
                        maxTicks: Int = 3000, in sim: Simulation) -> Bool {
        for _ in 0..<maxTicks {
            if condition(sim) { return true }
            sim.stepOneTick()
        }
        return condition(sim)
    }
}

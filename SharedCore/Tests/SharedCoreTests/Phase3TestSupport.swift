import Foundation
import XCTest
@testable import SharedCore

enum Phase3TestSupport {
    static let contentURL = TestPaths.content("terran.json")

    static let contentDirectory = TestPaths.contentDirectory

    static func catalog() throws -> ContentCatalog {
        return try ContentLoader.load(from: contentURL)
    }

    static func allRacesCatalog() throws -> ContentCatalog {
        return try ContentLoader.loadAll(from: contentDirectory)
    }

    static func makeSimulation(
        width: Int = 24,
        height: Int = 24,
        minerals: Int = 5000,
        gas: Int = 5000,
        supplyCap: Int = 60,
        extraPlayers: [Player] = [],
        extraEconomies: [PlayerEconomy] = [],
        catalog contentCatalog: ContentCatalog? = nil
    ) throws -> Simulation {
        let catalog = try contentCatalog ?? catalog()
        let map = GridMap(width: width, height: height)
        let player = Player(id: 0, name: "Terran")
        let eco = PlayerEconomy(playerID: 0,
                                resources: Resources(minerals: minerals, gas: gas),
                                supplyUsed: 0, supplyCap: supplyCap)
        var economies: [PlayerID: PlayerEconomy] = [0: eco]
        for e in extraEconomies { economies[e.playerID] = e }
        let state = GameState(players: [player] + extraPlayers,
                              map: map, economies: economies)
        return Simulation(config: GameConfiguration(tickHz: 30,
                                                    mapWidth: width, mapHeight: height),
                          initialState: state, catalog: catalog)
    }

    static func spawnCommandCenter(in sim: Simulation, at p: GridPosition) -> EntityID? {
        return sim.spawnEntity(typeKey: "terran_command_center", ownerID: 0, position: p)
    }
}

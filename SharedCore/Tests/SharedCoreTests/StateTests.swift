import XCTest
@testable import SharedCore

final class StateTests: XCTestCase {
    func testGameStateInitialization() {
        let players = [Player(id: 0, name: "P1"), Player(id: 1, name: "P2")]
        let state = GameState(players: players)
        XCTAssertEqual(state.tick, 0)
        XCTAssertEqual(state.players.count, 2)
        XCTAssertTrue(state.entities.isEmpty)
        XCTAssertEqual(state.nextEntityID, 1)
    }

    func testPlayerInitialization() {
        let p = Player(id: 3, name: "Neutral", isNeutral: true)
        XCTAssertEqual(p.id, 3)
        XCTAssertEqual(p.name, "Neutral")
        XCTAssertTrue(p.isNeutral)
        let q = Player(id: 0, name: "P0")
        XCTAssertFalse(q.isNeutral)
    }

    func testEntityCreation() {
        var state = GameState(players: [Player(id: 0, name: "P1")])
        let id1 = state.addEntity(typeKey: "test_unit", ownerID: 0, position: GridPosition(x: 2, y: 3))
        let id2 = state.addEntity(typeKey: "test_unit", ownerID: 0, position: GridPosition(x: 4, y: 5))
        XCTAssertEqual(id1, 1)
        XCTAssertEqual(id2, 2)
        XCTAssertEqual(state.entities.count, 2)
        XCTAssertEqual(state.entity(withID: id1)?.position, GridPosition(x: 2, y: 3))
        XCTAssertEqual(state.player(withID: 0)?.name, "P1")
    }

    func testEntityIDUniqueWithInjectedEntities() {
        let injected = Entity(id: 10, typeKey: "x", ownerID: 0, position: GridPosition(x: 0, y: 0))
        var state = GameState(players: [], entities: [injected])
        let newID = state.addEntity(typeKey: "y", ownerID: 0, position: GridPosition(x: 1, y: 1))
        XCTAssertEqual(newID, 11)
    }
}

import XCTest
@testable import SharedCore

final class SpatialTests: XCTestCase {
    private func makeMap() throws -> GridMap {
        return try GridMap(width: 10, height: 10, cells: Array(repeating: .plain, count: 100))
    }

    func testUnitFootprintOneCell() {
        let p = EntityPlacement(entityID: 1, origin: GridPosition(x: 3, y: 4), footprint: .unit)
        XCTAssertEqual(p.occupiedCells, [GridPosition(x: 3, y: 4)])
        XCTAssertEqual(p.footprint.cellCount, 1)
    }

    func testBuildingFootprintMultipleCells() {
        let fp = Footprint(width: 3, height: 2)
        let p = EntityPlacement(entityID: 2, origin: GridPosition(x: 1, y: 1), footprint: fp)
        let cells = p.occupiedCells
        XCTAssertEqual(cells.count, 6)
        XCTAssertTrue(cells.contains(GridPosition(x: 1, y: 1)))
        XCTAssertTrue(cells.contains(GridPosition(x: 3, y: 2)))
        XCTAssertFalse(cells.contains(GridPosition(x: 4, y: 1)))
    }

    func testFootprintValidation() {
        XCTAssertNoThrow(try Footprint(width: 2, height: 3).validate())
        XCTAssertThrowsError(try Footprint(width: 0, height: 3).validate())
    }

    func testFitsInBounds() throws {
        let map = try makeMap()
        let inside = EntityPlacement(entityID: 1, origin: GridPosition(x: 8, y: 8),
                                     footprint: Footprint(width: 2, height: 2))
        XCTAssertTrue(SpatialSystem.fitsInBounds(inside, in: map))
        let outside = EntityPlacement(entityID: 2, origin: GridPosition(x: 9, y: 9),
                                      footprint: Footprint(width: 2, height: 2))
        XCTAssertFalse(SpatialSystem.fitsInBounds(outside, in: map))
    }

    func testTerrainPassableCheck() throws {
        var map = try makeMap()
        map.setTerrain(.water, at: GridPosition(x: 2, y: 2))
        let p = EntityPlacement(entityID: 1, origin: GridPosition(x: 2, y: 2), footprint: .unit)
        XCTAssertFalse(SpatialSystem.terrainPassable(p, in: map))
        let p2 = EntityPlacement(entityID: 2, origin: GridPosition(x: 5, y: 5), footprint: .unit)
        XCTAssertTrue(SpatialSystem.terrainPassable(p2, in: map))
    }

    func testCollisionBetweenPlacements() throws {
        let map = try makeMap()
        let a = EntityPlacement(entityID: 1, origin: GridPosition(x: 2, y: 2),
                                footprint: Footprint(width: 2, height: 2))
        let overlapping = EntityPlacement(entityID: 2, origin: GridPosition(x: 3, y: 3), footprint: .unit)
        let separate = EntityPlacement(entityID: 3, origin: GridPosition(x: 6, y: 6), footprint: .unit)
        XCTAssertTrue(SpatialSystem.collides(overlapping, with: [a], in: map))
        XCTAssertFalse(SpatialSystem.collides(separate, with: [a], in: map))
        // 自身 ID 被忽略
        let selfSame = EntityPlacement(entityID: 1, origin: GridPosition(x: 2, y: 2), footprint: .unit)
        XCTAssertFalse(SpatialSystem.collides(selfSame, with: [a], in: map))
    }

    func testCanPlaceCombined() throws {
        let map = try makeMap()
        let building = EntityPlacement(entityID: 1, origin: GridPosition(x: 0, y: 0),
                                       footprint: Footprint(width: 3, height: 3))
        XCTAssertTrue(SpatialSystem.canPlace(building, among: [], in: map))
        let collider = EntityPlacement(entityID: 2, origin: GridPosition(x: 1, y: 1), footprint: .unit)
        XCTAssertFalse(SpatialSystem.canPlace(building, among: [collider], in: map))
    }
}

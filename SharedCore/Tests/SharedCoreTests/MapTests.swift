import XCTest
@testable import SharedCore

final class MapTests: XCTestCase {
    func testMapInitAndBounds() throws {
        let map = try GridMap(width: 8, height: 6, cells: Array(repeating: .plain, count: 48))
        XCTAssertEqual(map.width, 8)
        XCTAssertEqual(map.height, 6)
        XCTAssertEqual(map.cells.count, 48)
        XCTAssertTrue(map.isInBounds(GridPosition(x: 0, y: 0)))
        XCTAssertTrue(map.isInBounds(GridPosition(x: 7, y: 5)))
        XCTAssertFalse(map.isInBounds(GridPosition(x: 8, y: 0)))
        XCTAssertFalse(map.isInBounds(GridPosition(x: -1, y: 0)))
        XCTAssertFalse(map.isInBounds(GridPosition(x: 0, y: 6)))
        XCTAssertNil(map.index(x: -1, y: 0))
        XCTAssertEqual(map.index(x: 2, y: 3), 3 * 8 + 2)
    }

    func testCellCountMismatchError() {
        XCTAssertThrowsError(
            try GridMap(width: 4, height: 4, cells: Array(repeating: .plain, count: 15))
        ) { error in
            guard let me = error as? MapError else { return XCTFail("wrong error type") }
            if case .cellCountMismatch = me {} else { XCTFail("expected cellCountMismatch, got \(me)") }
        }
    }

    func testCoordinateConversion() throws {
        let map = try GridMap(width: 10, height: 10, tileWorldSize: 2.0,
                              cells: Array(repeating: .plain, count: 100))
        let world = map.gridToWorld(GridPosition(x: 3, y: 4))
        XCTAssertEqual(world.x, 7.0, accuracy: 1e-9)   // (3+0.5)*2
        XCTAssertEqual(world.y, 9.0, accuracy: 1e-9)   // (4+0.5)*2
        let back = map.worldToGrid(world)
        XCTAssertEqual(back, GridPosition(x: 3, y: 4))
        // 边界内其它点往返
        for x in 0..<10 {
            for y in 0..<10 {
                let p = GridPosition(x: x, y: y)
                XCTAssertEqual(map.worldToGrid(map.gridToWorld(p)), p)
            }
        }
    }

    func testTerrainPassabilityQuery() throws {
        var map = try GridMap(width: 3, height: 3, cells: Array(repeating: .plain, count: 9))
        XCTAssertTrue(map.isPassable(GridPosition(x: 1, y: 1)))
        XCTAssertTrue(map.setTerrain(.wall, at: GridPosition(x: 1, y: 1)))
        XCTAssertFalse(map.isPassable(GridPosition(x: 1, y: 1)))
        XCTAssertFalse(map.isPassable(GridPosition(x: 99, y: 99)))
        XCTAssertNil(map.terrain(at: GridPosition(x: -1, y: 0)))
    }

    func testMapResetRestoresTerrain() throws {
        var map = try GridMap(width: 3, height: 3, cells: Array(repeating: .plain, count: 9))
        let baseline = map
        map.setTerrain(.water, at: GridPosition(x: 0, y: 0))
        map.setTerrain(.highGround, at: GridPosition(x: 2, y: 2))
        XCTAssertNotEqual(map, baseline)
        map.reset()
        XCTAssertEqual(map, baseline)
    }
}

import XCTest
@testable import SharedCore

final class MapLoaderTests: XCTestCase {
    private func data(_ s: String) -> Data { return s.data(using: .utf8)! }

    func testLoadTestMapFromDisk() throws {
        // 自制测试地图（无版权问题），位于项目 Data/maps/，经 #filePath 动态定位。
        let url = TestPaths.map("test_map_01.json")
        let loaded = try MapLoader.loadMap(from: url)
        XCTAssertEqual(loaded.name, "test_map_01")
        XCTAssertEqual(loaded.grid.width, 16)
        XCTAssertEqual(loaded.grid.height, 12)
        XCTAssertEqual(loaded.grid.cells.count, 192)
        // 验证覆盖项生效
        XCTAssertEqual(loaded.grid.terrain(at: GridPosition(x: 0, y: 0)), .wall)
        XCTAssertEqual(loaded.grid.terrain(at: GridPosition(x: 5, y: 3)), .water)
        XCTAssertEqual(loaded.grid.terrain(at: GridPosition(x: 4, y: 8)), .highGround)
        XCTAssertFalse(loaded.grid.isPassable(GridPosition(x: 7, y: 3)))
        // 未覆盖处为默认平地
        XCTAssertEqual(loaded.grid.terrain(at: GridPosition(x: 9, y: 9)), .plain)
    }

    func testLoadFromMemoryWithOverrides() throws {
        let json = """
        {"name":"m","width":4,"height":4,"defaultTerrain":"lowGround",
         "overrides":[{"x":1,"y":2,"terrain":"wall"}]}
        """
        let loaded = try MapLoader.loadMap(from: data(json))
        XCTAssertEqual(loaded.name, "m")
        XCTAssertEqual(loaded.grid.terrain(at: GridPosition(x: 0, y: 0)), .lowGround)
        XCTAssertEqual(loaded.grid.terrain(at: GridPosition(x: 1, y: 2)), .wall)
        XCTAssertFalse(loaded.grid.isPassable(GridPosition(x: 1, y: 2)))
    }

    func testLoadWithFullCells() throws {
        let json = """
        {"name":"cells","width":2,"height":2,
         "cells":["plain","water","wall","highGround"]}
        """
        let loaded = try MapLoader.loadMap(from: data(json))
        XCTAssertEqual(loaded.grid.terrain(at: GridPosition(x: 0, y: 0)), .plain)
        XCTAssertEqual(loaded.grid.terrain(at: GridPosition(x: 1, y: 0)), .water)
        XCTAssertEqual(loaded.grid.terrain(at: GridPosition(x: 0, y: 1)), .wall)
        XCTAssertEqual(loaded.grid.terrain(at: GridPosition(x: 1, y: 1)), .highGround)
    }

    func testInvalidSizeError() {
        let json = "{\"width\":0,\"height\":5}"
        XCTAssertThrowsError(try MapLoader.loadMap(from: data(json))) { error in
            guard let de = error as? DataError else { return XCTFail("wrong error type") }
            if case .validationFailed = de {} else { XCTFail("expected validationFailed, got \(de)") }
        }
    }

    func testUnknownDefaultTerrainError() {
        let json = "{\"width\":4,\"height\":4,\"defaultTerrain\":\"lava\"}"
        XCTAssertThrowsError(try MapLoader.loadMap(from: data(json))) { error in
            guard let de = error as? DataError else { return XCTFail("wrong error type") }
            if case .validationFailed(let msg) = de {
                XCTAssertTrue(msg.contains("lava"))
            } else { XCTFail("expected validationFailed") }
        }
    }

    func testCellCountMismatchError() {
        let json = "{\"width\":4,\"height\":4,\"cells\":[\"plain\",\"plain\"]}"
        XCTAssertThrowsError(try MapLoader.loadMap(from: data(json))) { error in
            guard let de = error as? DataError else { return XCTFail("wrong error type") }
            if case .validationFailed(let msg) = de {
                XCTAssertTrue(msg.contains("不匹配"))
            } else { XCTFail("expected validationFailed") }
        }
    }

    func testOverrideOutOfBoundsError() {
        let json = """
        {"width":4,"height":4,"overrides":[{"x":9,"y":0,"terrain":"wall"}]}
        """
        XCTAssertThrowsError(try MapLoader.loadMap(from: data(json))) { error in
            guard let de = error as? DataError else { return XCTFail("wrong error type") }
            if case .validationFailed(let msg) = de {
                XCTAssertTrue(msg.contains("越界"))
            } else { XCTFail("expected validationFailed") }
        }
    }

    func testDecodeError() {
        let json = "{\"width\":\"oops\"}"
        XCTAssertThrowsError(try MapLoader.loadMap(from: data(json))) { error in
            guard let de = error as? DataError else { return XCTFail("wrong error type") }
            if case .decodeFailed = de {} else { XCTFail("expected decodeFailed") }
        }
    }
}

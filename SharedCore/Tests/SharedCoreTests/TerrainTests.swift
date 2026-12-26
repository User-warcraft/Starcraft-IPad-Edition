import XCTest
@testable import SharedCore

final class TerrainTests: XCTestCase {
    func testPassabilityByType() {
        XCTAssertTrue(TerrainType.plain.isPassable)
        XCTAssertTrue(TerrainType.lowGround.isPassable)
        XCTAssertTrue(TerrainType.highGround.isPassable)
        XCTAssertFalse(TerrainType.water.isPassable)
        XCTAssertFalse(TerrainType.wall.isPassable)
    }

    func testElevationLevels() {
        XCTAssertEqual(TerrainType.highGround.elevation, 1)
        XCTAssertEqual(TerrainType.plain.elevation, 0)
        XCTAssertEqual(TerrainType.lowGround.elevation, 0)
        XCTAssertEqual(TerrainType.water.elevation, 0)
        XCTAssertEqual(TerrainType.wall.elevation, 0)
    }

    func testAllTerrainTypesDecodable() throws {
        // 地形类型来自 JSON rawValue；确保所有 case 都能解码。
        for t in TerrainType.allCases {
            let json = "\"\(t.rawValue)\"".data(using: .utf8)!
            let decoded = try JSONDecoder().decode(TerrainType.self, from: json)
            XCTAssertEqual(decoded, t)
        }
    }

    func testVisionInfoReserved() {
        // Phase 2 只验证数据结构正确，不参与模拟。
        XCTAssertTrue(TerrainVisionInfo.default(for: .wall).blocksLineOfSight)
        XCTAssertFalse(TerrainVisionInfo.default(for: .plain).blocksLineOfSight)
        XCTAssertEqual(TerrainVisionInfo.default(for: .highGround).baseSightBonus, 1)
        XCTAssertEqual(TerrainVisionInfo.default(for: .lowGround).baseSightBonus, 0)
    }
}

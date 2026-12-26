import XCTest
@testable import SharedCore

final class DataLoaderTests: XCTestCase {
    private func tempFile(name: String, content: String) throws -> URL {
        let dir = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("SharedCoreTests-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let url = dir.appendingPathComponent(name)
        try content.write(to: url, atomically: true, encoding: .utf8)
        return url
    }

    func testLoadConfigurationSuccess() throws {
        let url = try tempFile(name: "game_config.json",
                               content: "{\"tickHz\":30,\"mapWidth\":64,\"mapHeight\":64}")
        let config = try DataLoader.loadConfiguration(from: url)
        XCTAssertEqual(config.tickHz, 30)
        XCTAssertEqual(config.mapWidth, 64)
        XCTAssertEqual(config.mapHeight, 64)
    }

    func testLoadConfigurationDecodeError() throws {
        let url = try tempFile(name: "bad.json", content: "{\"tickHz\":\"oops\"}")
        XCTAssertThrowsError(try DataLoader.loadConfiguration(from: url)) { error in
            guard let de = error as? DataError else { return XCTFail("wrong error type") }
            if case .decodeFailed = de {} else { XCTFail("expected decodeFailed, got \(de)") }
        }
    }

    func testLoadConfigurationValidationError() throws {
        let url = try tempFile(name: "invalid.json", content: "{\"tickHz\":0,\"mapWidth\":0,\"mapHeight\":0}")
        XCTAssertThrowsError(try DataLoader.loadConfiguration(from: url)) { error in
            guard let de = error as? DataError else { return XCTFail("wrong error type") }
            if case .validationFailed = de {} else { XCTFail("expected validationFailed, got \(de)") }
        }
    }

    func testFileNotFound() {
        let url = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("definitely-missing-\(UUID().uuidString).json")
        XCTAssertThrowsError(try DataLoader.loadConfiguration(from: url)) { error in
            guard let de = error as? DataError else { return XCTFail("wrong error type") }
            if case .fileNotFound = de {} else { XCTFail("expected fileNotFound, got \(de)") }
        }
    }

    func testLoadPlayersSuccess() throws {
        let url = try tempFile(name: "players.json",
                               content: "{\"players\":[{\"id\":0,\"name\":\"P1\"},{\"id\":2,\"name\":\"N\",\"isNeutral\":true}]}")
        let players = try DataLoader.loadPlayers(from: url)
        XCTAssertEqual(players.count, 2)
        XCTAssertFalse(players[0].isNeutral)
        XCTAssertTrue(players[1].isNeutral)
    }

    func testLoadPlayersDuplicateIDError() throws {
        let url = try tempFile(name: "dup.json",
                               content: "{\"players\":[{\"id\":1,\"name\":\"A\"},{\"id\":1,\"name\":\"B\"}]}")
        XCTAssertThrowsError(try DataLoader.loadPlayers(from: url)) { error in
            guard let de = error as? DataError else { return XCTFail("wrong error type") }
            if case .validationFailed = de {} else { XCTFail("expected validationFailed, got \(de)") }
        }
    }

    func testLoadPlayersEmptyError() throws {
        let url = try tempFile(name: "empty.json", content: "{\"players\":[]}")
        XCTAssertThrowsError(try DataLoader.loadPlayers(from: url))
    }
}

import XCTest
import Foundation
@testable import SharedCore

final class Phase8StressTests: XCTestCase {
    private struct Vector: Decodable {
        let name: String
        let version: Int
        let tickHz: Int
        let map: MapSpec
        let players: [PlayerID]
        let units: [UnitSpec]
        let resources: [ResourceSpec]
        let commands: [CommandSpec]
        let ticks: Int
        let expectedFingerprint: String
    }

    private struct MapSpec: Decodable { let width: Int; let height: Int; let defaultTerrain: String }
    private struct UnitSpec: Decodable {
        let typeKey: String; let ownerID: PlayerID; let x: Int; let y: Int
    }
    private struct ResourceSpec: Decodable {
        let kind: String; let x: Int; let y: Int; let remaining: Int
    }
    private struct CommandSpec: Decodable {
        let atTick: Int; let kind: String
        let entityID: EntityID?
        let nodeID: UInt64?
        let buildingID: EntityID?
        let targetID: EntityID?
        let typeKey: String?
        let to: [Int]?
    }

    /// 平台无关 FNV-1a 64 位指纹（跨平台测试向量不依赖 CryptoKit）。
    private static func sha256<T: Encodable>(_ value: T) throws -> String {
        let data = try DeterministicFingerprint.data(of: value)
        var hash: UInt64 = 0xcbf29ce484222325
        for byte in data {
            hash ^= UInt64(byte)
            hash = hash &* 0x100000001b3
        }
        return String(format: "%016llx", hash)
    }

    private static func loadVector() throws -> Vector {
        let url = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()   // SharedCoreTests
            .deletingLastPathComponent()   // Tests
            .appendingPathComponent("TestVectors/phase8_vector.json")
        return try JSONDecoder().decode(Vector.self, from: Data(contentsOf: url))
    }

    private static func runVector(_ vector: Vector) throws -> Simulation {
        let cat = try Phase6TestSupport.catalog()
        guard let terrain = TerrainType(rawValue: vector.map.defaultTerrain) else {
            throw DataError.validationFailed("vector terrain")
        }
        let map = GridMap(width: vector.map.width, height: vector.map.height,
                          defaultTerrain: terrain)
        let players = vector.players.map { Player(id: $0, name: "P\($0)") }
        let state = GameState(players: players, map: map)
        let sim = Simulation(config: GameConfiguration(tickHz: vector.tickHz,
                                                       mapWidth: map.width,
                                                       mapHeight: map.height),
                             initialState: state, catalog: cat)
        for r in vector.resources {
            guard let kind = ResourceKind(rawValue: r.kind) else { continue }
            _ = sim.addResourceNode(kind: kind,
                                    position: GridPosition(x: r.x, y: r.y),
                                    remaining: r.remaining)
        }
        for u in vector.units {
            guard sim.spawnEntity(typeKey: u.typeKey, ownerID: u.ownerID,
                                  position: GridPosition(x: u.x, y: u.y)) != nil else {
                throw DataError.validationFailed("vector unit \(u.typeKey)")
            }
        }
        sim.captureInitialState()
        let byTick = Dictionary(grouping: vector.commands, by: { $0.atTick })
        for _ in 0..<vector.ticks {
            for cmd in byTick[Int(sim.state.tick)] ?? [] {
                switch cmd.kind {
                case "gather":
                    if let e = cmd.entityID, let n = cmd.nodeID {
                        _ = sim.issueGather(workerID: e, nodeID: n)
                    }
                case "move":
                    if let e = cmd.entityID, let to = cmd.to, to.count == 2 {
                        _ = sim.issueMove(entityID: e,
                                          to: GridPosition(x: to[0], y: to[1]))
                    }
                case "train":
                    if let b = cmd.buildingID, let key = cmd.typeKey {
                        _ = sim.issueTrain(typeKey: key, from: b)
                    }
                case "attack":
                    if let e = cmd.entityID, let t = cmd.targetID {
                        _ = sim.issueAttack(attackerID: e, targetID: t)
                    }
                default: break
                }
            }
            sim.stepOneTick()
        }
        return sim
    }

    /// 跨平台确定性测试向量：Windows / macOS / iPadOS 同输入应得同 SHA256。
    func testCrossPlatformVectorDeterminism() throws {
        let vector = try Self.loadVector()
        let a = try Self.runVector(vector)
        let b = try Self.runVector(vector)
        let hashA = try Self.sha256(a.state)
        let hashB = try Self.sha256(b.state)
        XCTAssertEqual(hashA, hashB)
        if !vector.expectedFingerprint.isEmpty {
            XCTAssertEqual(hashA, vector.expectedFingerprint,
                           "跨平台向量指纹漂移，请检查确定性状态编码")
        } else {
            print("[VECTOR] expectedFingerprint=\(hashA)")
        }
    }

    /// 长时运行：双 Hard AI 1200 tick（40 秒游戏时间），状态可存档往返、重复运行一致。
    func testLongRunTwoHardAIsAndSaveRoundTrip() throws {
        let cat = try Phase6TestSupport.catalog()
        func makeSim() -> Simulation {
            let map = GridMap(width: 36, height: 28, defaultTerrain: .plain)
            let state = GameState(players: [Player(id: 0, name: "AI0"), Player(id: 1, name: "AI1")],
                                  map: map)
            let sim = Simulation(config: GameConfiguration(tickHz: 30, mapWidth: 36, mapHeight: 28),
                                 initialState: state, catalog: cat)
            for pid: PlayerID in [0, 1] {
                sim.configureEconomy(playerID: pid,
                                     resources: Resources(minerals: 500, gas: 100),
                                     supplyCap: 10)
                let cx = pid == 0 ? 3 : 28
                let cy = pid == 0 ? 3 : 21
                _ = sim.spawnEntity(typeKey: "terran_command_center", ownerID: pid,
                                    position: GridPosition(x: cx, y: cy))
                for offset in [(0, 5), (1, 5), (2, 5), (3, 5)] {
                    _ = sim.spawnEntity(typeKey: "terran_scv", ownerID: pid,
                                        position: GridPosition(x: cx + offset.0,
                                                               y: cy + offset.1))
                }
                _ = sim.addResourceNode(kind: .mineral,
                                        position: GridPosition(x: cx + 1, y: cy + 6),
                                        remaining: 4000)
                _ = sim.addResourceNode(kind: .gas,
                                        position: GridPosition(x: cx + 3, y: cy + 6),
                                        remaining: 3000)
                sim.enableAI(playerID: pid, difficulty: .hard)
            }
            sim.captureInitialState()
            return sim
        }

        let t0 = Date()
        let sim = makeSim()
        sim.advance(ticks: 1200)
        let elapsed = Date().timeIntervalSince(t0)
        print(String(format: "[PERF] long-run: 2 hard AIs x 1200 ticks = %.3fs, entities=%d",
                     elapsed, sim.state.entities.count))
        XCTAssertEqual(sim.state.tick, 1200)
        XCTAssertLessThan(sim.state.entities.count, 400)
        let data = try SaveSystem.encode(SaveFile(state: sim.state))
        let restored = try SaveSystem.decode(data)
        XCTAssertEqual(restored.state, sim.state)
        XCTAssertEqual(try Self.sha256(restored.state), try Self.sha256(sim.state))

        let again = makeSim()
        again.advance(ticks: 1200)
        XCTAssertEqual(try Self.sha256(again.state), try Self.sha256(sim.state))
    }

    /// 大规模战斗：60 vs 60 单位推进 300 tick，生命值/护盾/能量保持有限非负且确定性。
    func testLargeBattleVitalsAndDeterminism() throws {
        let cat = try Phase6TestSupport.catalog()
        func makeSim() -> Simulation {
            let map = GridMap(width: 48, height: 30, defaultTerrain: .plain)
            let state = GameState(players: [Player(id: 0, name: "Terran"), Player(id: 1, name: "Zerg")],
                                  map: map)
            let sim = Simulation(config: GameConfiguration(tickHz: 30, mapWidth: 48, mapHeight: 30),
                                 initialState: state, catalog: cat)
            for i in 0..<60 {
                let x = 6 + (i % 10), y = 8 + (i / 10)
                _ = sim.spawnEntity(typeKey: "terran_marine", ownerID: 0,
                                    position: GridPosition(x: x, y: y))
                _ = sim.spawnEntity(typeKey: "zerg_zergling", ownerID: 1,
                                    position: GridPosition(x: 30 + (i % 10), y: 8 + (i / 10)))
            }
            sim.captureInitialState()
            return sim
        }
        let t0 = Date()
        let sim = makeSim()
        sim.advance(ticks: 300)
        let elapsed = Date().timeIntervalSince(t0)
        print(String(format: "[PERF] large battle: 120 units x 300 ticks = %.3fs, alive=%d",
                     elapsed, sim.state.entities.count))
        for v in sim.state.vitals.values {
            XCTAssertTrue(v.hp.isFinite && v.hp >= 0)
            XCTAssertTrue(v.shields.isFinite && v.shields >= 0)
            XCTAssertTrue(v.energy.isFinite && v.energy >= 0)
        }
        let again = makeSim()
        again.advance(ticks: 300)
        XCTAssertEqual(try Self.sha256(sim.state), try Self.sha256(again.state))
    }

    /// 异常输入健壮性：越界、未知类型、无效目标、负时间不得崩溃或破坏状态。
    func testInvalidInputsDoNotCorruptState() throws {
        let cat = try Phase6TestSupport.catalog()
        let map = GridMap(width: 12, height: 12, defaultTerrain: .plain)
        let state = GameState(players: [Player(id: 0, name: "P0")], map: map,
                              economies: [0: PlayerEconomy(playerID: 0,
                                                           resources: Resources(minerals: 100, gas: 0),
                                                           supplyCap: 20)])
        let sim = Simulation(config: GameConfiguration(tickHz: 30, mapWidth: 12, mapHeight: 12),
                             initialState: state, catalog: cat)
        let worker = sim.spawnEntity(typeKey: "terran_scv", ownerID: 0,
                                     position: GridPosition(x: 2, y: 2))!
        let before = try Self.sha256(sim.state)
        XCTAssertEqual(sim.issueMove(entityID: worker, to: GridPosition(x: -1, y: 0)), .invalidGoal)
        XCTAssertEqual(sim.issueMove(entityID: 9999, to: GridPosition(x: 3, y: 3)), .entityNotFound)
        XCTAssertEqual(sim.issueAttack(attackerID: worker, targetID: 9999), .invalidTarget)
        XCTAssertEqual(sim.issueGather(workerID: worker, nodeID: 9999), .invalidNode)
        XCTAssertEqual(sim.issueTrain(typeKey: "not_exist", from: worker), .invalidTypeKey)
        XCTAssertEqual(sim.issueBuild(typeKey: "not_exist", at: GridPosition(x: 4, y: 4),
                                      builderID: worker), .invalidTypeKey)
        XCTAssertEqual(sim.castAbility(abilityKey: "not_exist", casterID: worker), .unknownAbility)
        XCTAssertEqual(sim.castAbility(abilityKey: "terran_ability_stim_pack", casterID: worker),
                       .abilityUnavailable)
        XCTAssertEqual(sim.issueLoad(transportID: 9999, passengerID: worker), .invalidTransport)
        XCTAssertEqual(sim.issueStop(entityID: 9999), false)
        XCTAssertEqual(sim.advance(elapsedSeconds: -10), 0)
        XCTAssertEqual(sim.advance(elapsedSeconds: .nan), 0)
        XCTAssertEqual(sim.advance(elapsedSeconds: .infinity), 0)
        XCTAssertEqual(try Self.sha256(sim.state), before)
        sim.stepOneTick()
        XCTAssertEqual(sim.state.tick, 1)
    }
}

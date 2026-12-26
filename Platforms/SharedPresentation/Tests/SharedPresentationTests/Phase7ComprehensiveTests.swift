import XCTest
import Foundation
import SharedCore
@testable import SharedPresentation

final class Phase7ComprehensiveTests: XCTestCase {
    func testSnapshotFogThreeStatesAndMinimap() throws {
        let session = Phase7TestSupport.makeSession()
        let sim = try session.startCampaign(levelIndex: 0)
        let initial = session.snapshot()!
        XCTAssertFalse(initial.entities.isEmpty, "开局首帧可见性必须已初始化")
        XCTAssertTrue(initial.tiles.contains { $0.fog == .visible })
        sim.advance(ticks: 5)
        let snap = session.snapshot()!
        XCTAssertEqual(snap.tick, 5)
        XCTAssertGreaterThan(snap.tileCount, 0)
        let fogs = Set(snap.tiles.map { $0.fog })
        XCTAssertTrue(fogs.contains(.visible))
        XCTAssertTrue(fogs.contains(.explored) || fogs.contains(.hidden))
        XCTAssertTrue(snap.entities.contains { $0.selected == false })
        XCTAssertEqual(snap.minimap.width, sim.state.map!.width)
        XCTAssertEqual(snap.minimap.height, sim.state.map!.height)
        XCTAssertFalse(snap.minimap.blips.isEmpty)
        XCTAssertEqual(snap.minimap.viewport, snap.camera.visibleMapRect)
    }

    func testCommandRouterMoveBuildTrainAndStop() throws {
        let session = Phase7TestSupport.makeSession()
        let sim = try session.startSkirmish(
            mapFile: "maps/test_map_06_mission01.json",
            humanRace: .terran, aiDifficulty: .easy, fogEnabled: false)
        let cat = Phase7TestSupport.catalog
        let workers = sim.state.entities.filter {
            $0.ownerID == 0 && cat.unit($0.typeKey)?.isWorker == true
        }.sorted { $0.id < $1.id }
        XCTAssertFalse(workers.isEmpty)
        let worker = workers[0]
        session.selection.replace(with: [worker.id])
        let origin = worker.position
        // 主基地 4x4 占据出生点附近，移动到空闲格（工人外侧）。
        let target = GridPosition(x: origin.x, y: origin.y + 2)
        let move = CommandRouter.dispatch(.move(to: target), simulation: sim,
                                          selection: session.selection, playerID: 0)
        XCTAssertTrue(move.accepted, "\(String(describing: move.detail))")
        XCTAssertEqual(move.cues, [.move])

        let buildResult = CommandRouter.dispatch(
            .build(typeKey: "terran_supply_depot", at: GridPosition(x: 6, y: 6)),
            simulation: sim, selection: session.selection, playerID: 0)
        XCTAssertTrue(buildResult.accepted, "\(String(describing: buildResult.detail))")

        let stop = CommandRouter.dispatch(.stop, simulation: sim,
                                          selection: session.selection, playerID: 0)
        XCTAssertTrue(stop.accepted)
        XCTAssertNil(sim.state.movements[worker.id])

        let building = sim.state.entities.first {
            $0.ownerID == 0 && $0.typeKey == "terran_command_center"
        }!
        session.selection.replace(with: [building.id])
        let train = CommandRouter.dispatch(.train(typeKey: "terran_scv",
                                                  buildingID: building.id),
                                           simulation: sim, selection: session.selection,
                                           playerID: 0)
        XCTAssertTrue(train.accepted, "\(String(describing: train.detail))")
        sim.advance(ticks: 1)
        XCTAssertNotNil(sim.state.productionStates[building.id])
    }

    func testCommandRouterRejectsInvalidRequests() throws {
        let session = Phase7TestSupport.makeSession()
        let sim = try session.startSkirmish(
            mapFile: "maps/test_map_06_mission01.json",
            humanRace: .terran, aiDifficulty: .easy, fogEnabled: false)
        let empty = SelectionState()
        XCTAssertEqual(CommandRouter.dispatch(.stop, simulation: sim,
                                              selection: empty, playerID: 0).rejection,
                       .noSelection)
        let enemy = sim.state.entities.first { $0.ownerID == 1 }!
        session.selection.replace(with: [enemy.id])
        XCTAssertEqual(CommandRouter.dispatch(.stop, simulation: sim,
                                              selection: session.selection, playerID: 0).rejection,
                       .noSelection)
        XCTAssertEqual(CommandRouter.dispatch(.build(typeKey: "not_exist",
                                                     at: GridPosition(x: 1, y: 1)),
                                              simulation: sim, selection: SelectionState(),
                                              playerID: 0).rejection, .noSelection)
    }

    func testSessionTouchToSelectionAndCommandPipeline() throws {
        let session = Phase7TestSupport.makeSession()
        let sim = try session.startSkirmish(
            mapFile: "maps/test_map_06_mission01.json",
            humanRace: .terran, aiDifficulty: .easy, fogEnabled: false)
        let cat = Phase7TestSupport.catalog
        let worker = sim.state.entities.first {
            $0.ownerID == 0 && cat.unit($0.typeKey)?.isWorker == true
        }!
        let point = session.camera.screen(for: worker.position)
        let cues = session.process([
            .fingerDown(id: 1, at: point),
            .fingerUp(id: 1, at: point)
        ], elapsedSeconds: 0.016)
        XCTAssertEqual(session.selection.entityIDs, [worker.id])
        XCTAssertTrue(cues.contains(.select) || session.audioBus.pending.contains(.select))

        // 框选所有己方可见单位
        let topLeft = session.camera.screen(for: GridPosition(x: 0, y: 0))
        let bottomRight = session.camera.screen(for: GridPosition(x: sim.state.map!.width - 1,
                                                                  y: sim.state.map!.height - 1))
        _ = session.process([
            .fingerDown(id: 2, at: topLeft),
            .fingerMove(id: 2, to: bottomRight),
            .fingerUp(id: 2, at: bottomRight)
        ])
        XCTAssertGreaterThan(session.selection.entityIDs.count, 1,
                             "rect=\(ScreenRect.between(topLeft, bottomRight)) camera=\(session.camera) own=\(sim.state.entities.filter { $0.ownerID == 0 })")

        // HUD 建造按钮 → 二次点击地图落点
        session.selection.replace(with: [worker.id])
        let hud = session.hud()!
        let buildCmd = hud.commands.first { $0.kind == .build && $0.enabled }!
        XCTAssertTrue(session.activate(buildCmd)!.accepted)
        guard case .build(let key) = session.targeting else {
            return XCTFail("expected build targeting")
        }
        XCTAssertEqual(key, buildCmd.key)
        let placement = GridPosition(x: 6, y: 6)
        let outcome = session.handle(.selectAt(session.camera.screen(for: placement),
                                               additive: false))
        XCTAssertTrue(outcome?.accepted == true, "outcome=\(String(describing: outcome)) placement=\(placement)")
        XCTAssertEqual(session.targeting, .none)
    }

    func testSessionSaveRestoreAndSettings() throws {
        let session = Phase7TestSupport.makeSession()
        let sim = try session.startCampaign(levelIndex: 0)
        sim.advance(ticks: 30)
        let expectedTick = sim.state.tick
        let saveURL = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("phase7_save_\(UUID().uuidString).json")
        defer { try? FileManager.default.removeItem(at: saveURL) }
        try session.saveCurrent(to: saveURL)
        XCTAssertEqual(session.availableSaves(in: saveURL.deletingLastPathComponent())
            .filter { $0.url == saveURL }.first?.tick, expectedTick)

        let restored = try session.restoreSave(from: saveURL)
        XCTAssertEqual(restored.state.tick, expectedTick)
        XCTAssertEqual(Phase7TestSupport.jsonString(restored.state),
                       Phase7TestSupport.jsonString(sim.state))
        XCTAssertEqual(session.snapshot(), {
            let copy = Phase7TestSupport.makeSession()
            _ = try? copy.restoreSave(from: saveURL)
            return copy.snapshot()
        }())
    }

    func testIdenticalSessionsProduceIdenticalSnapshotAndHUD() throws {
        func runOnce() throws -> (String, String) {
            let s = Phase7TestSupport.makeSession()
            let sim = try s.startSkirmish(mapFile: "maps/test_map_06_mission01.json",
                                         humanRace: .terran, aiDifficulty: .easy,
                                         fogEnabled: true)
            let worker = sim.state.entities.first {
                $0.ownerID == 0 && Phase7TestSupport.catalog.unit($0.typeKey)?.isWorker == true
            }!
            s.selection.replace(with: [worker.id])
            sim.advance(ticks: 20)
            _ = s.advance(elapsedSeconds: 0.0)
            return (Phase7TestSupport.jsonString(s.snapshot()!),
                    Phase7TestSupport.jsonString(s.hud()!))
        }
        let a = try runOnce()
        let b = try runOnce()
        XCTAssertEqual(a.0, b.0)
        XCTAssertEqual(a.1, b.1)
    }

    func testSelectionResolverHitTestAndDoubleTap() throws {
        let session = Phase7TestSupport.makeSession()
        let sim = try session.startSkirmish(
            mapFile: "maps/test_map_06_mission01.json",
            humanRace: .terran, aiDifficulty: .easy, fogEnabled: false)
        let cat = Phase7TestSupport.catalog
        let workers = sim.state.entities.filter {
            $0.ownerID == 0 && cat.unit($0.typeKey)?.isWorker == true
        }.sorted { $0.id < $1.id }
        let first = workers[0]
        let hit = SelectionResolver.entity(at: session.camera.screen(for: first.position),
                                           camera: session.camera, state: sim.state,
                                           catalog: cat, viewerPlayerID: 0)
        XCTAssertEqual(hit?.id, first.id)
        let same = SelectionResolver.sameTypeVisible(typeKey: first.typeKey,
                                                     state: sim.state, catalog: cat,
                                                     ownerID: 0)
        XCTAssertEqual(same.count, workers.count)
        let rect = ScreenRect(minX: 0, minY: 0,
                              maxX: session.camera.viewportWidth,
                              maxY: session.camera.viewportHeight)
        let boxed = SelectionResolver.entities(in: rect, camera: session.camera,
                                               state: sim.state, catalog: cat,
                                               ownerID: 0)
        XCTAssertEqual(boxed.count, workers.count)
    }
}

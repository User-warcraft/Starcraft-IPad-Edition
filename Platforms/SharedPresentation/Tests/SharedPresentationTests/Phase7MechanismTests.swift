import XCTest
import Foundation
import SharedCore
@testable import SharedPresentation

final class Phase7MechanismTests: XCTestCase {
    /// SwiftUI ForEach 无显式 id: 时要求元素符合 Identifiable；此测试防止 iPad 层编译回归。
    func testHUDModelsConformToIdentifiable() {
        func requireIdentifiable<T: Identifiable>(_: T.Type) {}
        requireIdentifiable(SelectionCard.self)
        requireIdentifiable(HUDCommand.self)
        requireIdentifiable(HUDObjective.self)
    }

    func testCameraCoordinateRoundTripAndClamp() {
        var cam = CameraState(centerX: 20, centerY: 15, zoom: 1.0,
                              viewportWidth: 640, viewportHeight: 480)
        let p = GridPosition(x: 18, y: 14)
        let screen = cam.screen(for: p)
        XCTAssertEqual(cam.grid(at: screen), p)
        XCTAssertEqual(CameraState.clampZoom(99), CameraState.maxZoom)
        XCTAssertEqual(CameraState.clampZoom(0.01), CameraState.minZoom)

        cam.clamp(mapWidth: 32, mapHeight: 24)
        // 视口 640 / 32 = 20 格半宽 10，中心被钳制在 [10, 22]。
        XCTAssertGreaterThanOrEqual(cam.centerX, 10.0)
        XCTAssertLessThanOrEqual(cam.centerX, 22.0)
        XCTAssertGreaterThanOrEqual(cam.centerY, 7.5)
        XCTAssertLessThanOrEqual(cam.centerY, 16.5)
    }

    func testCameraZoomAroundAnchorPreservesGrid() {
        var cam = CameraState(centerX: 16, centerY: 16,
                              viewportWidth: 640, viewportHeight: 480)
        let anchor = ScreenPoint(x: 200, y: 150)
        let before = cam.grid(at: anchor)
        cam.zoom(by: 1.5, anchor: anchor, mapWidth: 64, mapHeight: 64)
        XCTAssertEqual(cam.zoom, 1.5, accuracy: 1e-9)
        XCTAssertEqual(cam.grid(at: anchor), before)
        let beforePan = (cam.centerX, cam.centerY)
        cam.pan(screenDX: 64, screenDY: -32, mapWidth: 64, mapHeight: 64)
        XCTAssertLessThan(cam.centerX, beforePan.0)
        XCTAssertGreaterThan(cam.centerY, beforePan.1)
    }

    func testSelectionAddTogglePruneAndControlGroups() {
        var sel = SelectionState(entityIDs: [3, 1, 3, 2])
        XCTAssertEqual(sel.entityIDs, [1, 2, 3])
        sel.toggle(2)
        XCTAssertEqual(sel.entityIDs, [1, 3])
        sel.add([2, 4])
        XCTAssertEqual(sel.entityIDs, [1, 2, 3, 4])

        let state = GameState(players: [Player(id: 0, name: "P0")],
                              entities: [
                                  Entity(id: 1, typeKey: "terran_marine", ownerID: 0,
                                         position: GridPosition(x: 1, y: 1)),
                                  Entity(id: 3, typeKey: "terran_marine", ownerID: 0,
                                         position: GridPosition(x: 2, y: 1)),
                                  Entity(id: 9, typeKey: "terran_marine", ownerID: 1,
                                         position: GridPosition(x: 3, y: 1))
                              ])
        sel.prune(in: state, ownerID: 0)
        XCTAssertEqual(sel.entityIDs, [1, 3])

        let sim = Simulation(config: GameConfiguration(tickHz: 30, mapWidth: 16, mapHeight: 16),
                             initialState: state, catalog: Phase7TestSupport.catalog)
        sel.assignControlGroup(slot: 1, simulation: sim, ownerID: 0)
        XCTAssertEqual(sel.group(at: 1)?.entityIDs, [1, 3])
        sel.replace(with: [])
        XCTAssertTrue(sel.recallControlGroup(slot: 1, simulation: sim, ownerID: 0))
        XCTAssertEqual(sel.entityIDs, [1, 3])
    }

    func testTouchGestureRouterSingleAndMultiTouch() {
        let router = TouchGestureRouter()
        // 单击
        var intents = router.handle([
            .fingerDown(id: 1, at: ScreenPoint(x: 100, y: 100)),
            .fingerUp(id: 1, at: ScreenPoint(x: 102, y: 101))
        ])
        XCTAssertEqual(intents.count, 1)
        guard case .selectAt(let pt, let additive) = intents[0] else {
            return XCTFail("expected selectAt")
        }
        XCTAssertEqual(pt.x, 102)
        XCTAssertFalse(additive)

        // 快速双击
        router.advanceClock(0.2)
        intents = router.handle([
            .fingerDown(id: 1, at: ScreenPoint(x: 102, y: 101)),
            .fingerUp(id: 1, at: ScreenPoint(x: 104, y: 101))
        ])
        guard case .doubleTap = intents.first else { return XCTFail("expected doubleTap") }

        // 单指拖动框选
        router.advanceClock(1.0)
        intents = router.handle([
            .fingerDown(id: 1, at: ScreenPoint(x: 50, y: 50)),
            .fingerMove(id: 1, to: ScreenPoint(x: 200, y: 180)),
            .fingerUp(id: 1, at: ScreenPoint(x: 200, y: 180))
        ])
        guard case .boxSelect(let rect, _) = intents.first else {
            return XCTFail("expected boxSelect, got \(intents)")
        }
        XCTAssertEqual(rect.width, 150)
        XCTAssertEqual(rect.height, 130)

        // 长按
        intents = router.handle([
            .fingerDown(id: 1, at: ScreenPoint(x: 80, y: 80)),
            .longPressRecognized(at: ScreenPoint(x: 80, y: 80))
        ])
        guard case .longPress = intents.first else { return XCTFail("expected longPress") }

        // 双指平移 + 缩放
        router.reset()
        intents = router.handle([
            .fingerDown(id: 1, at: ScreenPoint(x: 100, y: 100)),
            .fingerDown(id: 2, at: ScreenPoint(x: 200, y: 100)),
            .fingerMove(id: 1, to: ScreenPoint(x: 90, y: 100)),
            .fingerMove(id: 2, to: ScreenPoint(x: 230, y: 100))
        ])
        let pans = intents.filter { if case .pan = $0 { return true } else { return false } }
        let zooms = intents.filter { if case .zoom = $0 { return true } else { return false } }
        XCTAssertEqual(pans.count, 2)
        XCTAssertEqual(zooms.count, 2)
        var cumulative = 1.0
        for intent in zooms {
            if case .zoom(let factor, _) = intent { cumulative *= factor }
        }
        XCTAssertEqual(cumulative, 140.0 / 100.0, accuracy: 1e-9)
    }

    func testTouchGestureRouterDeterministic() {
        let events: [RawTouchEvent] = [
            .fingerDown(id: 1, at: ScreenPoint(x: 10, y: 20)),
            .fingerMove(id: 1, to: ScreenPoint(x: 40, y: 60)),
            .fingerUp(id: 1, at: ScreenPoint(x: 40, y: 60)),
            .command(.stop)
        ]
        let a = TouchGestureRouter()
        let b = TouchGestureRouter()
        a.advanceClock(0.5)
        b.advanceClock(0.5)
        XCTAssertEqual(a.handle(events), b.handle(events))
    }

    func testAudioCueBusAndAnimationTimeline() {
        var bus = AudioCueBus()
        bus.enqueue([.move, .move, .attack, .move], atTick: 10)
        XCTAssertEqual(bus.drain(), [.move, .attack])
        bus.enqueue([.move], atTick: 11)
        XCTAssertTrue(bus.drain().isEmpty)
        bus.enqueue([.move], atTick: 14)
        XCTAssertEqual(bus.drain(), [.move])

        var tl = AnimationTimeline()
        let id = tl.push(kind: .explosion, position: GridPosition(x: 3, y: 4),
                         tick: 10, durationTicks: 10)
        XCTAssertEqual(id, 1)
        XCTAssertEqual(tl.active(at: 15).first?.progress ?? -1, 0.5, accuracy: 1e-9)
        XCTAssertEqual(tl.active(at: 20).count, 1)
        tl.prune(before: 21)
        XCTAssertTrue(tl.events.isEmpty)
    }

    func testSettingsValidationAndPersistence() throws {
        var s = GameSettings(masterVolume: 2.0, musicVolume: -1.0,
                             hudScale: 9.0, defaultAIDifficulty: "invalid")
        s.normalize()
        XCTAssertEqual(s.masterVolume, 1.0)
        XCTAssertEqual(s.musicVolume, 0.0)
        XCTAssertEqual(s.hudScale, 1.4)
        XCTAssertEqual(s.defaultAIDifficulty, "medium")

        let url = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("phase7_settings_\(UUID().uuidString).json")
        defer { try? FileManager.default.removeItem(at: url) }
        try SettingsStore.save(s, to: url)
        let loaded = SettingsStore.load(from: url)
        XCTAssertTrue(loaded.recovered)
        XCTAssertEqual(loaded.settings, s)

        try "corrupted".write(to: url, atomically: true, encoding: .utf8)
        let fallback = SettingsStore.load(from: url)
        XCTAssertFalse(fallback.recovered)
        XCTAssertEqual(fallback.settings, GameSettings())
    }

    func testHUDViewModelCommandsAndAlerts() throws {
        let session = Phase7TestSupport.makeSession()
        let sim = try session.startSkirmish(
            mapFile: "maps/test_map_06_mission01.json",
            humanRace: .terran, aiDifficulty: .easy, fogEnabled: false)
        _ = sim
        let hud = session.hud()!
        XCTAssertEqual(hud.minerals, 400)
        XCTAssertEqual(hud.gas, 100)
        XCTAssertEqual(hud.supplyCap, 20) // 初始 10 + 指挥中心提供 10
        let worker = sim.state.entities.first {
            $0.ownerID == 0 && Phase7TestSupport.catalog.unit($0.typeKey)?.isWorker == true
        }!
        session.selection.replace(with: [worker.id])
        let workerHUD = session.hud()!
        XCTAssertTrue(workerHUD.commands.contains { $0.kind == .build })
        XCTAssertTrue(workerHUD.commands.contains { $0.kind == .stop })
        XCTAssertEqual(workerHUD.selection.count, 1)
        XCTAssertEqual(workerHUD.timeString, "00:00")
        XCTAssertTrue(workerHUD.debug.entityCount > 0)
    }
}

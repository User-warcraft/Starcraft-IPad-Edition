import Foundation
import UIKit
import QuartzCore
import Combine
import SharedCore
import SharedPresentation

/// SwiftUI 与 GameSessionController 之间的桥接。
/// 所有 UI 状态在主线程发布；渲染循环由 CADisplayLink 驱动，模拟仍按固定步长推进。
@MainActor
final class GameHost: ObservableObject {
    @Published var snapshot: PresentationSnapshot?
    @Published var hud: HUDViewModel?
    @Published var menu: MenuScreen = .mainMenu
    @Published var statusMessage: String?
    @Published var saveSlots: [SaveSlotInfo] = []
    @Published var availableMaps: [String] = []
    @Published var availableCampaigns: [String] = []
    @Published var lastError: String?
    @Published var settings: GameSettings {
        didSet {
            session.settings = settings
            session.persistSettings()
            audio.setVolume(settings.effectiveSfxVolume)
        }
    }

    let session: GameSessionController
    private let audio = AudioEngine()
    private var displayLink: CADisplayLink?
    private var lastTimestamp: CFTimeInterval = 0
    private var fpsSamples: [Double] = []
    private var lastHUDPublish: CFTimeInterval = 0

    init() {
        let root = GameHost.resolveDataRoot()
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first
        let settingsURL = docs?.appendingPathComponent("settings.json")
        self.session = GameSessionController(dataRoot: root, settingsURL: settingsURL,
                                             viewportWidth: 1024, viewportHeight: 768)
        self.session.autoSaveURL = docs?.appendingPathComponent("autosave.json")
        self.settings = self.session.settings
        self.audio.setVolume(settings.effectiveSfxVolume)
        refreshLibrary()
    }

    static func resolveDataRoot() -> URL {
        if let content = Bundle.main.url(forResource: "terran", withExtension: "json",
                                         subdirectory: "Data/content") {
            return content.deletingLastPathComponent().deletingLastPathComponent()
        }
        if let resource = Bundle.main.resourceURL {
            return resource.appendingPathComponent("Data")
        }
        return FileManager.default.urls(for: .documentDirectory,
                                        in: .userDomainMask).first ?? URL(fileURLWithPath: ".")
    }

    func startLoop() {
        guard displayLink == nil else { return }
        let link = CADisplayLink(target: self, selector: #selector(tick(_:)))
        link.preferredFramesPerSecond = 60
        link.add(to: .main, forMode: .common)
        displayLink = link
    }

    func stopLoop() {
        displayLink?.invalidate()
        displayLink = nil
    }

    @objc private func tick(_ link: CADisplayLink) {
        let now = link.timestamp
        if lastTimestamp > 0 {
            let dt = min(0.25, max(0.0, now - lastTimestamp))
            fpsSamples.append(dt)
            if fpsSamples.count > 30 { fpsSamples.removeFirst() }
            let avg = fpsSamples.reduce(0, +) / Double(fpsSamples.count)
            session.fps = avg > 0 ? 1.0 / avg : 0

            let cues = session.advance(elapsedSeconds: dt)
            for cue in cues { audio.play(cue) }
            if now - lastHUDPublish >= 0.10 {
                lastHUDPublish = now
                publishState()
            }
        }
        lastTimestamp = now
    }

    func publishState() {
        snapshot = session.snapshot()
        hud = session.hud()
        statusMessage = session.statusMessage
        menu = session.menu
    }

    func refreshLibrary() {
        let fm = FileManager.default
        let mapsDir = session.dataRoot.appendingPathComponent("maps")
        availableMaps = (try? fm.contentsOfDirectory(atPath: mapsDir.path))?
            .filter { $0.hasSuffix(".json") }
            .map { "maps/\($0)" }
            .sorted() ?? []
        let campaignsDir = session.dataRoot.appendingPathComponent("campaigns")
        availableCampaigns = (try? fm.contentsOfDirectory(atPath: campaignsDir.path))?
            .filter { $0.hasSuffix(".json") }
            .map { String($0.dropLast(5)) }
            .sorted() ?? []
        let docs = fm.urls(for: .documentDirectory, in: .userDomainMask).first
        if let docs = docs {
            saveSlots = session.availableSaves(in: docs)
        }
    }

    func startCampaign(id: String, levelIndex: Int = 0) {
        do {
            _ = try session.startCampaign(id: id, levelIndex: levelIndex)
            lastError = nil
            publishState()
            startLoop()
        } catch {
            lastError = error.localizedDescription
        }
    }

    func startSkirmish(mapFile: String, race: Race, difficulty: AIDifficulty) {
        do {
            _ = try session.startSkirmish(mapFile: mapFile,
                                          humanRace: race,
                                          aiDifficulty: difficulty,
                                          fogEnabled: true)
            lastError = nil
            publishState()
            startLoop()
        } catch {
            lastError = error.localizedDescription
        }
    }

    func saveGame() {
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first
        let url = docs?.appendingPathComponent("slot_manual.json")
        guard let url = url else { return }
        do {
            try session.saveCurrent(to: url)
            refreshLibrary()
            publishState()
        } catch {
            lastError = error.localizedDescription
        }
    }

    func loadGame(_ url: URL) {
        do {
            _ = try session.restoreSave(from: url)
            lastError = nil
            publishState()
            startLoop()
        } catch {
            lastError = error.localizedDescription
        }
    }

    func handleTouch(_ events: [RawTouchEvent]) {
        let cues = session.process(events)
        for cue in cues { audio.play(cue) }
        publishState()
    }

    func activate(_ command: HUDCommand) {
        let outcome = session.activate(command)
        if let outcome = outcome, !outcome.cues.isEmpty {
            for cue in outcome.cues { audio.play(cue) }
        }
        if let detail = outcome?.detail, outcome?.accepted == false {
            statusMessage = detail
        }
        publishState()
    }

    func setAdditiveSelection(_ enabled: Bool) {
        session.gestureRouter.setAdditiveSelection(enabled)
    }

    func enterMenu(_ screen: MenuScreen) {
        session.enterMenu(screen)
        if screen == .mainMenu { stopLoop() }
        publishState()
    }
}

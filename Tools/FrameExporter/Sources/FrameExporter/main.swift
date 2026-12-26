import Foundation
import SharedCore
import SharedPresentation

struct FrameRecord: Codable {
    let index: Int
    let tick: UInt64
    let label: String
    let snapshot: PresentationSnapshot
    let hud: HUDViewModel
}

struct ExportBundle: Codable {
    let version: Int
    let source: String
    let mapFile: String
    let viewerPlayerID: PlayerID
    let frames: [FrameRecord]
}

func fail(_ message: String) -> Never {
    FileHandle.standardError.write(Data(("FrameExporter ERROR: " + message + "\n").utf8))
    exit(1)
}

let args = CommandLine.arguments
let cwd = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
let dataRoot = args.count > 1 ? URL(fileURLWithPath: args[1]) : cwd.appendingPathComponent("Data")
let outputURL = args.count > 2
    ? URL(fileURLWithPath: args[2])
    : dataRoot.deletingLastPathComponent().appendingPathComponent("Documentation/BuildReports/phase7_frames.json")

let mapFile = "maps/test_map_06_mission01.json"

do {
    let session = GameSessionController(dataRoot: dataRoot,
                                        viewportWidth: 640,
                                        viewportHeight: 480)
    let sim = try session.startSkirmish(mapFile: mapFile,
                                        humanRace: .terran,
                                        aiDifficulty: .easy,
                                        fogEnabled: true)
    guard let catalog = session.catalog else { fail("catalog unavailable") }

    var frames: [FrameRecord] = []
    let targets: [(UInt64, String)] = [
        (0, "开局：主基地与四名工人"),
        (30, "选中工人并下达建造/训练指令"),
        (150, "工人往返采矿，补给站建造中"),
        (360, "补给站完成，人口上限提升"),
        (600, "持续生产与 AI 对手发展"),
        (900, "中盘：经济与军事扩张")
    ]

    func capture(index: Int, label: String) throws {
        guard let snap = session.snapshot(), let hud = session.hud() else {
            fail("snapshot unavailable at tick \(sim.state.tick)")
        }
        frames.append(FrameRecord(index: index, tick: sim.state.tick,
                                  label: label, snapshot: snap, hud: hud))
    }

    try capture(index: 0, label: targets[0].1)

    var current = sim.state.tick
    for (idx, target) in targets.dropFirst().enumerated() {
        let delta = target.0 > current ? target.0 - current : 0
        if delta > 0 {
            _ = session.advance(elapsedSeconds: Double(delta) / 30.0)
            current = sim.state.tick
        }
        if idx == 0 {
            let workers = sim.state.entities.filter {
                $0.ownerID == 0 && catalog.unit($0.typeKey)?.isWorker == true
            }.sorted { $0.id < $1.id }
            session.selection.replace(with: workers.map { $0.id })
            _ = session.handle(.command(.build(typeKey: "terran_supply_depot",
                                               at: GridPosition(x: 6, y: 6))))
            if let cc = sim.state.entities.first(where: { $0.ownerID == 0 &&
                $0.typeKey == "terran_command_center" }) {
                session.selection.replace(with: [cc.id])
                _ = session.handle(.command(.train(typeKey: "terran_scv",
                                                   buildingID: cc.id)))
            }
            let marine = sim.state.entities.first { $0.ownerID == 0 &&
                $0.typeKey == "terran_marine" }
            if let marine = marine {
                session.selection.replace(with: [marine.id])
                _ = session.handle(.command(.move(to: GridPosition(x: 8, y: 6))))
            }
        }
        if idx == 2 {
            // 镜头跟随战场中段
            session.camera.center(on: GridPosition(x: 9, y: 6),
                                  mapWidth: sim.state.map?.width ?? 1,
                                  mapHeight: sim.state.map?.height ?? 1)
        }
        try capture(index: idx + 1, label: target.1)
    }

    let bundle = ExportBundle(version: 1,
                              source: "SharedCore + SharedPresentation (real simulation)",
                              mapFile: mapFile,
                              viewerPlayerID: 0,
                              frames: frames)
    let encoder = JSONEncoder()
    encoder.outputFormatting = [.sortedKeys]
    let data = try encoder.encode(bundle)
    let dir = outputURL.deletingLastPathComponent()
    if !FileManager.default.fileExists(atPath: dir.path) {
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    }
    try data.write(to: outputURL, options: .atomic)
    print("FrameExporter OK: wrote \(frames.count) frames, \(data.count) bytes -> \(outputURL.path)")
} catch {
    fail("\(error)")
}

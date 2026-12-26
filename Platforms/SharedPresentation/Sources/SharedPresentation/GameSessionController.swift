import Foundation
import SharedCore

/// 菜单/界面栈（说明书 9.1）。
public enum MenuScreen: String, Codable, Equatable, Sendable {
    case mainMenu
    case campaign
    case skirmish
    case loadGame
    case settings
    case about
    case inGame
    case pause
}

/// 命令目标选择模式（技能/建造/装载的纯触控二次确认）。
public enum TargetingMode: Equatable, Sendable {
    case none
    case build(typeKey: String)
    case ability(abilityKey: String)
    case load
}

/// 会话错误。
public enum SessionError: Error, Equatable, CustomStringConvertible {
    case noCatalog(String)
    case noSimulation
    case invalidMap(String)
    case invalidSpawn(String)

    public var description: String {
        switch self {
        case .noCatalog(let d): return "内容目录不可用: \(d)"
        case .noSimulation: return "当前没有运行中的对局"
        case .invalidMap(let d): return "地图不可用: \(d)"
        case .invalidSpawn(let d): return "出生点不可用: \(d)"
        }
    }
}

/// 游戏会话控制器：串联 SharedCore、表现层视图模型、手势、音效与动画。
/// Windows 可完整运行并测试；iPadOS SwiftUI/SpriteKit 仅负责把输入/画面接到此类。
public final class GameSessionController {
    public let dataRoot: URL
    public let settingsURL: URL?
    public var settings: GameSettings

    public private(set) var catalog: ContentCatalog?
    public private(set) var simulation: Simulation?
    public private(set) var campaignRunner: CampaignRunner?
    public private(set) var campaign: CampaignDefinition?
    public private(set) var menu: MenuScreen = .mainMenu

    public var playerID: PlayerID = 0
    public var camera: CameraState
    public var selection = SelectionState()
    public let gestureRouter: TouchGestureRouter
    public var audioBus = AudioCueBus()
    public var animations = AnimationTimeline()
    public var overlays: [RenderOverlay] = []
    public var targeting: TargetingMode = .none
    public var lastOutcome: CommandOutcome?
    public var statusMessage: String?
    public var fps: Double = 0
    public var autoSaveURL: URL?

    private var lastObservedTick: UInt64 = 0
    private var knownEntityPositions: [EntityID: GridPosition] = [:]
    private var knownEntityIDs: Set<EntityID> { Set(knownEntityPositions.keys) }

    public init(dataRoot: URL,
                settingsURL: URL? = nil,
                viewportWidth: Double = 1024.0,
                viewportHeight: Double = 768.0) {
        self.dataRoot = dataRoot
        self.settingsURL = settingsURL
        if let url = settingsURL {
            self.settings = SettingsStore.load(from: url).settings
        } else {
            self.settings = GameSettings()
        }
        self.camera = CameraState(centerX: 20, centerY: 20,
                                  viewportWidth: viewportWidth,
                                  viewportHeight: viewportHeight)
        self.gestureRouter = TouchGestureRouter()
    }

    // MARK: - 内容加载与对局启动

    public func loadCatalog() throws -> ContentCatalog {
        if let catalog = catalog { return catalog }
        let loaded = try ContentLoader.loadAll(from: dataRoot.appendingPathComponent("content"))
        catalog = loaded
        return loaded
    }

    public func loadCampaign(id: String = "test_campaign") throws -> CampaignDefinition {
        let cat = try loadCatalog()
        let def = try CampaignLoader.loadCampaign(
            from: dataRoot.appendingPathComponent("campaigns/\(id).json"),
            dataRoot: dataRoot, catalog: cat)
        campaign = def
        settings.lastCampaignID = id
        persistSettings()
        return def
    }

    public func startCampaign(id: String = "test_campaign", levelIndex: Int = 0) throws -> Simulation {
        let def = try loadCampaign(id: id)
        let cat = try loadCatalog()
        let runner = CampaignRunner(campaign: def, catalog: cat, dataRoot: dataRoot)
        let sim = try runner.startLevel(index: levelIndex)
        campaignRunner = runner
        attach(sim, playerID: def.levels[levelIndex].humanPlayerID)
        statusMessage = def.levels[levelIndex].name
        return sim
    }

    /// 自定义/遭遇战：按地图元数据出生点自动布置指挥中心与初始工人，并启用 AI。
    public func startSkirmish(
        mapFile: String,
        humanRace: Race = .terran,
        aiDifficulty: AIDifficulty = .medium,
        fogEnabled: Bool = true
    ) throws -> Simulation {
        let cat = try loadCatalog()
        let loaded: LoadedMap
        do {
            loaded = try MapLoader.loadMap(from: dataRoot.appendingPathComponent(mapFile))
        } catch {
            throw SessionError.invalidMap(error.localizedDescription)
        }
        guard loaded.metadata.spawns.count >= 2 else {
            throw SessionError.invalidSpawn("地图至少需要两个出生点")
        }
        let config = GameConfiguration(tickHz: 30,
                                       mapWidth: loaded.grid.width,
                                       mapHeight: loaded.grid.height)
        let players = loaded.metadata.spawns.map {
            Player(id: $0.playerID, name: $0.playerID == 0 ? "玩家" : "电脑 \($0.playerID)")
        }
        let state = GameState(players: players, map: loaded.grid,
                              mapRules: loaded.rules, fogEnabled: fogEnabled)
        let sim = Simulation(config: config, initialState: state,
                             catalog: cat, mapRules: loaded.rules)
        for p in players {
            sim.configureEconomy(playerID: p.id,
                                 resources: Resources(minerals: 400, gas: 100),
                                 supplyCap: 10)
        }
        for anchor in loaded.metadata.resources {
            sim.addResourceNode(kind: anchor.kind, position: anchor.position,
                                remaining: anchor.remaining)
        }
        for spawn in loaded.metadata.spawns {
            let race = spawn.race ?? (spawn.playerID == 0 ? humanRace : humanRace == .terran ? .zerg : .terran)
            let prefix: String
            switch race {
            case .terran: prefix = "terran"
            case .protoss: prefix = "protoss"
            case .zerg: prefix = "zerg"
            }
            let centerKey = "\(prefix)_command_center"
            let fallbackCenter = cat.units.values.first {
                $0.race == race && $0.isBuilding && $0.isResourceDropoff
            }?.key
            guard let center = (cat.unit(centerKey) != nil ? centerKey : fallbackCenter),
                  let workerKey = cat.units.values.first(where: {
                      $0.race == race && $0.isWorker
                  })?.key else {
                throw SessionError.invalidSpawn("种族 \(race) 缺少初始建筑或工人")
            }
            guard let centerID = sim.spawnEntity(typeKey: center, ownerID: spawn.playerID,
                                                 position: spawn.position) else {
                throw SessionError.invalidSpawn("无法生成 \(center) @ \(spawn.position)")
            }
            _ = centerID
            // 按距出生点由近及远寻找空闲格，避免与 4x4 主基地/矿点重叠。
            var blocked = Set<GridPosition>()
            for e in sim.state.entities where sim.catalog?.unit(e.typeKey)?.isBuilding == true {
                let fp = sim.catalog?.unit(e.typeKey)?.footprint ?? .unit
                for dy in 0..<fp.height {
                    for dx in 0..<fp.width {
                        blocked.insert(GridPosition(x: e.position.x + dx,
                                                    y: e.position.y + dy))
                    }
                }
            }
            for node in sim.state.resourceNodes { blocked.insert(node.position) }
            var candidates: [(Int, Int, GridPosition)] = []
            for dy in -4...5 {
                for dx in -4...5 {
                    let pos = GridPosition(x: spawn.position.x + dx,
                                           y: spawn.position.y + dy)
                    candidates.append((abs(dx) + abs(dy), dx * dx + dy * dy, pos))
                }
            }
            candidates.sort {
                if $0.0 != $1.0 { return $0.0 < $1.0 }
                if $0.1 != $1.1 { return $0.1 < $1.1 }
                if $0.2.x != $1.2.x { return $0.2.x < $1.2.x }
                return $0.2.y < $1.2.y
            }
            var spawned = 0
            for (_, _, pos) in candidates where spawned < 4 {
                guard loaded.grid.isPassable(pos), !blocked.contains(pos),
                      sim.spawnEntity(typeKey: workerKey, ownerID: spawn.playerID,
                                      position: pos) != nil else { continue }
                blocked.insert(pos)
                spawned += 1
            }
            // 初始工人自动就近采矿，使遭遇战开局经济可运转。
            for entity in sim.state.entities where entity.ownerID == spawn.playerID &&
                cat.unit(entity.typeKey)?.isWorker == true {
                let node = sim.state.resourceNodes
                    .filter { $0.kind == .mineral && $0.remaining > 0 }
                    .sorted { a, b in
                        let da = abs(a.position.x - entity.position.x) +
                                 abs(a.position.y - entity.position.y)
                        let db = abs(b.position.x - entity.position.x) +
                                 abs(b.position.y - entity.position.y)
                        return da == db ? a.id < b.id : da < db
                    }.first
                if let node = node { _ = sim.issueGather(workerID: entity.id, nodeID: node.id) }
            }
            if spawn.playerID != 0 {
                sim.enableAI(playerID: spawn.playerID, difficulty: aiDifficulty)
            }
        }
        sim.captureInitialState()
        settings.lastMapChoice = mapFile
        settings.defaultAIDifficulty = aiDifficulty.rawValue
        persistSettings()
        campaignRunner = nil
        campaign = nil
        attach(sim, playerID: 0)
        statusMessage = loaded.name
        return sim
    }

    // MARK: - 存档与恢复

    public func saveCurrent(to url: URL) throws {
        guard let sim = simulation else { throw SessionError.noSimulation }
        if let runner = campaignRunner {
            try runner.saveCurrent(to: url)
        } else {
            let file = SaveFile(campaignID: nil, levelIndex: 0, state: sim.state)
            try SaveSystem.save(file, to: url)
        }
        statusMessage = "游戏已保存"
        audioBus.enqueue([.uiTap], atTick: sim.state.tick)
    }

    public func restoreSave(from url: URL) throws -> Simulation {
        let cat = try loadCatalog()
        let file = try SaveSystem.load(from: url)
        let sim: Simulation
        if let campaignID = file.campaignID {
            let def = try loadCampaign(id: campaignID)
            let runner = CampaignRunner(campaign: def, catalog: cat, dataRoot: dataRoot)
            sim = try runner.restore(from: url)
            campaignRunner = runner
            campaign = def
        } else {
            let config = GameConfiguration(tickHz: 30,
                                           mapWidth: file.state.map?.width ?? 64,
                                           mapHeight: file.state.map?.height ?? 64)
            sim = Simulation(config: config, initialState: file.state,
                             catalog: cat, mapRules: file.state.mapRules)
            sim.captureInitialState()
            campaignRunner = nil
            campaign = nil
        }
        attach(sim, playerID: file.state.players.first?.id ?? 0)
        statusMessage = "已读取存档（tick \(file.state.tick)）"
        audioBus.enqueue([.uiTap], atTick: file.state.tick)
        return sim
    }

    public func availableSaves(in directory: URL) -> [SaveSlotInfo] {
        guard let files = try? FileManager.default.contentsOfDirectory(
            at: directory, includingPropertiesForKeys: [.fileSizeKey],
            options: [.skipsHiddenFiles]) else { return [] }
        var out: [SaveSlotInfo] = []
        for url in files.sorted(by: { $0.lastPathComponent < $1.lastPathComponent })
            where url.pathExtension == "json" {
            guard let file = try? SaveSystem.load(from: url) else { continue }
            out.append(SaveSlotInfo(url: url, campaignID: file.campaignID,
                                    levelIndex: file.levelIndex,
                                    tick: file.state.tick,
                                    playerCount: file.state.players.count,
                                    formatVersion: file.formatVersion))
        }
        return out
    }

    public func persistSettings() {
        guard let url = settingsURL else { return }
        settings.normalize()
        try? SettingsStore.save(settings, to: url)
    }

    // MARK: - 生命周期

    private func attach(_ sim: Simulation, playerID: PlayerID) {
        simulation = sim
        self.playerID = playerID
        selection = SelectionState()
        animations = AnimationTimeline()
        overlays = []
        targeting = .none
        audioBus = AudioCueBus()
        lastOutcome = nil
        lastObservedTick = sim.state.tick
        knownEntityPositions = Dictionary(uniqueKeysWithValues:
            sim.state.entities.map { ($0.id, $0.position) })
        gestureRouter.reset()
        sim.refreshVisibility()
        camera.center(on: sim.state.entities.first(where: { $0.ownerID == playerID })?.position
                      ?? GridPosition(x: 0, y: 0),
                      mapWidth: sim.state.map?.width ?? 1,
                      mapHeight: sim.state.map?.height ?? 1)
        menu = .inGame
    }

    public func enterMenu(_ screen: MenuScreen) {
        menu = screen
        if screen == .pause { simulation?.pause() }
        if screen == .inGame { simulation?.resume() }
    }

    public func pause() {
        simulation?.pause()
        menu = .pause
    }

    public func resume() {
        simulation?.resume()
        menu = .inGame
    }

    public func reset() {
        guard let sim = simulation else { return }
        sim.reset()
        selection = SelectionState()
        animations = AnimationTimeline()
        overlays = []
        targeting = .none
        lastObservedTick = sim.state.tick
        knownEntityPositions = Dictionary(uniqueKeysWithValues:
            sim.state.entities.map { ($0.id, $0.position) })
        statusMessage = "已重置对局"
    }

    /// 渲染循环调用：以固定步长推进核心，并派生动画/音效/自动存档。
    @discardableResult
    public func advance(elapsedSeconds: Double) -> [AudioCue] {
        guard let sim = simulation, !sim.isPaused else { return [] }
        let before = sim.state.tick
        let advanced = sim.advance(elapsedSeconds: elapsedSeconds)
        if advanced > 0 {
            observeStateChanges(from: before, to: sim.state.tick)
            if settings.autoSaveEnabled, let url = autoSaveURL,
               sim.state.tick % (30 * 60) == 0 {
                try? saveCurrent(to: url)
            }
        }
        return audioBus.drain()
    }

    private func observeStateChanges(from oldTick: UInt64, to newTick: UInt64) {
        guard let sim = simulation, let cat = catalog else { return }
        let currentIDs = Set(sim.state.entities.map { $0.id })
        for id in knownEntityIDs.subtracting(currentIDs).sorted() {
            let pos = knownEntityPositions[id] ?? GridPosition(x: 0, y: 0)
            animations.push(kind: .explosion, position: pos,
                            tick: newTick, durationTicks: 12)
            audioBus.enqueue([.alert], atTick: newTick)
        }
        for id in currentIDs.subtracting(knownEntityIDs).sorted() {
            if let e = sim.state.entity(withID: id) {
                animations.push(kind: .spawn, position: e.position,
                                tick: newTick, durationTicks: 15)
            }
        }
        var nextPositions: [EntityID: GridPosition] = [:]
        nextPositions.reserveCapacity(sim.state.entities.count)
        for e in sim.state.entities { nextPositions[e.id] = e.position }
        knownEntityPositions = nextPositions
        selection.prune(in: sim.state, ownerID: playerID)
        if let scenario = sim.state.scenarioState, scenario.status != .running {
            menu = .pause
            audioBus.enqueue([scenario.status == .victory ? .victory : .defeat],
                             atTick: newTick, cooldownTicks: 0)
            statusMessage = scenario.status == .victory ? "任务完成" : "任务失败"
        }
        animations.prune(before: newTick)
        _ = oldTick
        _ = cat
    }

    // MARK: - 输入与快照

    public func process(_ events: [RawTouchEvent], elapsedSeconds: Double = 0) -> [AudioCue] {
        gestureRouter.advanceClock(elapsedSeconds)
        let intents = gestureRouter.handle(events)
        for intent in intents {
            handle(intent)
        }
        return audioBus.drain()
    }

    @discardableResult
    public func handle(_ intent: TouchIntent) -> CommandOutcome? {
        guard let sim = simulation, let cat = catalog else {
            lastOutcome = .rejected(.noSelection, detail: "没有运行中的对局")
            return lastOutcome
        }
        let state = sim.state
        switch intent {
        case .selectAt(let point, let additive):
            if targeting != .none {
                // 目标选择模式：点击建筑/单位/地面完成二次确认。
                return completeTargeting(at: point)
            }
            if let entity = SelectionResolver.entity(at: point, camera: camera,
                                                     state: state, catalog: cat,
                                                     viewerPlayerID: playerID) {
                if entity.ownerID == playerID {
                    if additive { selection.toggle(entity.id) }
                    else { selection.replace(with: [entity.id]) }
                    audioBus.enqueue([.select], atTick: state.tick)
                    overlays = []
                    return .success
                }
                // 点击敌方单位：若已有选中己方单位则下发攻击命令。
                if !selection.isEmpty {
                    let outcome = CommandRouter.dispatch(.attack(targetID: entity.id),
                                                         simulation: sim,
                                                         selection: selection,
                                                         playerID: playerID)
                    record(outcome, at: entity.position)
                    return outcome
                }
                return .rejected(.notOwned)
            }
            if let node = SelectionResolver.resourceNode(at: point, camera: camera,
                                                         state: state,
                                                         viewerPlayerID: playerID) {
                // 点击资源节点：若选中工人则下发采集，否则取消选择。
                if !selection.isEmpty {
                    let outcome = CommandRouter.dispatch(.gather(nodeID: node.id),
                                                         simulation: sim,
                                                         selection: selection,
                                                         playerID: playerID)
                    record(outcome, at: node.position)
                    return outcome
                }
            }
            if !additive {
                selection.clear()
                overlays = []
            }
            return .success

        case .boxSelect(let rect, let additive):
            let ids = SelectionResolver.entities(in: rect, camera: camera,
                                                 state: state, catalog: cat,
                                                 ownerID: playerID)
            if additive { selection.add(ids) } else { selection.replace(with: ids) }
            if !ids.isEmpty { audioBus.enqueue([.select], atTick: state.tick) }
            overlays = []
            return .success

        case .doubleTap(let point):
            if let entity = SelectionResolver.entity(at: point, camera: camera,
                                                     state: state, catalog: cat,
                                                     viewerPlayerID: playerID),
               entity.ownerID == playerID {
                let ids = SelectionResolver.sameTypeVisible(typeKey: entity.typeKey,
                                                            state: state, catalog: cat,
                                                            ownerID: playerID)
                selection.replace(with: ids)
                audioBus.enqueue([.select], atTick: state.tick)
                return .success
            }
            return nil

        case .longPress(let point):
            // 长按呼出上下文：若命中己方单位则选中并打开对应指令提示。
            if let entity = SelectionResolver.entity(at: point, camera: camera,
                                                     state: state, catalog: cat,
                                                     viewerPlayerID: playerID),
               entity.ownerID == playerID {
                selection.replace(with: [entity.id])
                statusMessage = "已选中 \(cat.unit(entity.typeKey)?.name ?? entity.typeKey)，使用下方命令面板"
            }
            audioBus.enqueue([.uiTap], atTick: state.tick)
            return .success

        case .pan(let dx, let dy):
            camera.pan(screenDX: dx * settings.panSpeed,
                       screenDY: dy * settings.panSpeed,
                       mapWidth: state.map?.width ?? 1,
                       mapHeight: state.map?.height ?? 1)
            return nil

        case .zoom(let factor, let anchor):
            camera.zoom(by: factor, anchor: anchor,
                        mapWidth: state.map?.width ?? 1,
                        mapHeight: state.map?.height ?? 1)
            return nil

        case .command(let command):
            let outcome = CommandRouter.dispatch(command, simulation: sim,
                                                 selection: selection,
                                                 playerID: playerID)
            record(outcome, at: nil)
            return outcome

        case .controlGroup(let slot, let assign):
            if assign {
                selection.assignControlGroup(slot: slot, simulation: sim,
                                             ownerID: playerID)
            } else if selection.recallControlGroup(slot: slot, simulation: sim,
                                                   ownerID: playerID),
                      let firstID = selection.entityIDs.first,
                      let entity = state.entity(withID: firstID) {
                camera.center(on: entity.position,
                              mapWidth: state.map?.width ?? 1,
                              mapHeight: state.map?.height ?? 1)
            }
            audioBus.enqueue([.uiTap], atTick: state.tick)
            return .success

        case .cancel:
            targeting = .none
            overlays = []
            return nil
        }
    }

    /// 由 HUD 命令按钮触发（支持需要二次点选地图的建造/技能/装载）。
    @discardableResult
    public func activate(_ command: HUDCommand) -> CommandOutcome? {
        guard let sim = simulation else { return nil }
        switch command.kind {
        case .build:
            targeting = .build(typeKey: command.key)
            statusMessage = "选择建造位置：\(command.label)"
            audioBus.enqueue([.uiTap], atTick: sim.state.tick)
            return .success
        case .ability:
            targeting = .ability(abilityKey: command.key)
            statusMessage = "选择技能目标：\(command.label)"
            audioBus.enqueue([.uiTap], atTick: sim.state.tick)
            return .success
        case .load:
            targeting = .load
            statusMessage = "选择要装载的己方单位"
            return .success
        case .stop:
            return handle(.command(.stop))
        case .train:
            guard let buildingID = selection.entityIDs.first(where: {
                sim.state.entity(withID: $0)?.ownerID == playerID
            }) else { return .rejected(.noSelection) }
            return handle(.command(.train(typeKey: command.key, buildingID: buildingID)))
        case .research:
            guard let buildingID = selection.entityIDs.first(where: {
                sim.state.entity(withID: $0)?.ownerID == playerID
            }) else { return .rejected(.noSelection) }
            return handle(.command(.research(upgradeKey: command.key,
                                             buildingID: buildingID)))
        case .unload:
            guard let transportID = selection.entityIDs.first(where: {
                sim.state.transports[$0] != nil
            }) else { return .rejected(.noSelection) }
            return handle(.command(.unload(transportID: transportID, at: nil)))
        case .rally:
            statusMessage = "选择集结点"
            return .success
        }
    }

    private func completeTargeting(at point: ScreenPoint) -> CommandOutcome? {
        guard let sim = simulation, let cat = catalog else { return nil }
        let grid = camera.grid(at: point)
        let mode = targeting
        targeting = .none
        overlays = []
        switch mode {
        case .build(let typeKey):
            let outcome = CommandRouter.dispatch(.build(typeKey: typeKey, at: grid),
                                                 simulation: sim,
                                                 selection: selection,
                                                 playerID: playerID)
            record(outcome, at: grid)
            return outcome
        case .ability(let abilityKey):
            let target = SelectionResolver.entity(at: point, camera: camera,
                                                  state: sim.state, catalog: cat,
                                                  viewerPlayerID: playerID)
            let outcome = CommandRouter.dispatch(
                .cast(abilityKey: abilityKey, targetID: target?.id, at: grid),
                simulation: sim, selection: selection, playerID: playerID)
            record(outcome, at: grid)
            return outcome
        case .load:
            if let target = SelectionResolver.entity(at: point, camera: camera,
                                                     state: sim.state, catalog: cat,
                                                     viewerPlayerID: playerID),
               target.ownerID == playerID,
               let transportID = selection.entityIDs.first(where: {
                   sim.state.transports[$0] != nil
               }) {
                let outcome = CommandRouter.dispatch(
                    .load(transportID: transportID, passengerID: target.id),
                    simulation: sim, selection: selection, playerID: playerID)
                record(outcome, at: target.position)
                return outcome
            }
            return .rejected(.unknownEntity)
        case .none:
            return nil
        }
    }

    private func record(_ outcome: CommandOutcome, at position: GridPosition?) {
        lastOutcome = outcome
        if !outcome.accepted {
            statusMessage = outcome.detail ?? "命令无法执行"
        }
        audioBus.enqueue(outcome.cues, atTick: simulation?.state.tick ?? 0)
        if outcome.accepted, let pos = position {
            animations.push(kind: .moveMarker, position: pos,
                            tick: simulation?.state.tick ?? 0, durationTicks: 12)
        }
    }

    public func snapshot() -> PresentationSnapshot? {
        guard let sim = simulation, let cat = catalog else { return nil }
        return SnapshotBuilder.build(state: sim.state, catalog: cat,
                                     camera: camera, selection: selection,
                                     viewerPlayerID: playerID,
                                     animations: animations.active(at: sim.state.tick),
                                     overlays: overlays)
    }

    public func hud() -> HUDViewModel? {
        guard let sim = simulation, let cat = catalog else { return nil }
        return HUDViewModel.build(state: sim.state, catalog: cat,
                                  selection: selection, playerID: playerID,
                                  fps: fps)
    }
}

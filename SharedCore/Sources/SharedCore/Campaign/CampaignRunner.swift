import Foundation

/// 战役关卡运行器：负责按关卡定义加载地图、布置初始场景、启用 AI、绑定场景并管理存档。
/// 不持有全局可变状态；关卡切换明确通过 startLevel / advanceToNextLevel。
public final class CampaignRunner {
    public let campaign: CampaignDefinition
    public let catalog: ContentCatalog
    public let dataRoot: URL
    public private(set) var currentLevelIndex: Int = 0
    public private(set) var simulation: Simulation?

    public init(campaign: CampaignDefinition, catalog: ContentCatalog, dataRoot: URL) {
        self.campaign = campaign
        self.catalog = catalog
        self.dataRoot = dataRoot
    }

    public var isCampaignCompleted: Bool {
        return currentLevelIndex >= campaign.levels.count
    }

    public var currentLevel: CampaignLevel? {
        guard currentLevelIndex >= 0, currentLevelIndex < campaign.levels.count else { return nil }
        return campaign.levels[currentLevelIndex]
    }

    /// 启动指定关卡（索引从 0 开始），返回可直接推进的 Simulation。
    @discardableResult
    public func startLevel(index: Int) throws -> Simulation {
        guard index >= 0, index < campaign.levels.count else {
            throw CampaignError.invalidDefinition("关卡索引越界: \(index)")
        }
        let level = campaign.levels[index]
        let loaded = try MapLoader.loadMap(
            from: dataRoot.appendingPathComponent(level.mapFile))
        let config = GameConfiguration(tickHz: 30,
                                       mapWidth: loaded.grid.width,
                                       mapHeight: loaded.grid.height)
        let players = level.players.map { Player(id: $0.id, name: $0.name) }
        var state = GameState(players: players, map: loaded.grid,
                              mapRules: loaded.rules, fogEnabled: level.fogEnabled)
        for eco in level.initialResources {
            state.economies[eco.playerID] = PlayerEconomy(
                playerID: eco.playerID,
                resources: Resources(minerals: eco.minerals, gas: eco.gas),
                supplyCap: eco.supplyCap ?? 0
            )
        }
        let sim = Simulation(config: config, initialState: state,
                             catalog: catalog, mapRules: loaded.rules)
        for anchor in loaded.metadata.resources {
            sim.addResourceNode(kind: anchor.kind, position: anchor.position,
                                remaining: anchor.remaining)
        }
        for unit in level.initialUnits {
            guard let id = sim.spawnEntity(typeKey: unit.typeKey, ownerID: unit.ownerID,
                                           position: unit.position) else {
                throw CampaignError.invalidDefinition(
                    "关卡 \(level.id) 初始单位无法生成: \(unit.typeKey) @ \(unit.position)")
            }
            // 关卡初始工人自动开采最近矿脉，使自制战役开局即可运转经济。
            if catalog.unit(unit.typeKey)?.isWorker == true {
                let nearest = sim.state.resourceNodes
                    .filter { $0.kind == .mineral && $0.remaining > 0 }
                    .sorted { a, b in
                        let da = abs(a.position.x - unit.position.x) +
                                 abs(a.position.y - unit.position.y)
                        let db = abs(b.position.x - unit.position.x) +
                                 abs(b.position.y - unit.position.y)
                        if da != db { return da < db }
                        return a.id < b.id
                    }.first
                if let node = nearest {
                    _ = sim.issueGather(workerID: id, nodeID: node.id)
                }
            }
        }
        for p in level.players {
            if let raw = p.difficulty, let ai = AIDifficulty(rawValue: raw) {
                sim.enableAI(playerID: p.id, difficulty: ai)
            }
        }
        sim.attachScenario(level.scenario, fogEnabled: level.fogEnabled)
        simulation = sim
        currentLevelIndex = index
        return sim
    }

    /// 进入下一关；已是最后一关时返回 nil。
    @discardableResult
    public func advanceToNextLevel() throws -> Simulation? {
        guard currentLevelIndex + 1 < campaign.levels.count else { return nil }
        return try startLevel(index: currentLevelIndex + 1)
    }

    /// 保存当前关卡进度。
    public func saveCurrent(to url: URL) throws {
        guard let sim = simulation else {
            throw SaveError.invalidSnapshot("当前没有运行中的关卡")
        }
        let file = SaveFile(campaignID: campaign.id,
                            levelIndex: currentLevelIndex,
                            state: sim.state)
        try SaveSystem.save(file, to: url)
    }

    /// 从存档恢复关卡；静态关卡定义按 campaignID + levelIndex 重新绑定。
    @discardableResult
    public func restore(from url: URL) throws -> Simulation {
        let file = try SaveSystem.load(from: url)
        guard file.campaignID == campaign.id else {
            throw SaveError.invalidSnapshot("存档所属战役不匹配: \(String(describing: file.campaignID))")
        }
        guard file.levelIndex >= 0, file.levelIndex < campaign.levels.count else {
            throw SaveError.invalidSnapshot("存档关卡索引越界: \(file.levelIndex)")
        }
        let level = campaign.levels[file.levelIndex]
        let loaded = try MapLoader.loadMap(
            from: dataRoot.appendingPathComponent(level.mapFile))
        let config = GameConfiguration(tickHz: 30,
                                       mapWidth: loaded.grid.width,
                                       mapHeight: loaded.grid.height)
        let sim = Simulation(config: config, initialState: file.state,
                             catalog: catalog, mapRules: loaded.rules)
        sim.scenarioDefinition = level.scenario
        sim.initialState = file.state
        simulation = sim
        currentLevelIndex = file.levelIndex
        return sim
    }
}

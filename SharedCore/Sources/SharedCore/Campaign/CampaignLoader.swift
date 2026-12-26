import Foundation

// MARK: - 战役与关卡数据定义

public struct CampaignPlayerConfig: Codable, Equatable, Sendable {
    public let id: PlayerID
    public let name: String
    public let race: Race?
    /// 为空表示该玩家由人类控制；否则为 easy/medium/hard。
    public let difficulty: String?

    public init(id: PlayerID, name: String, race: Race? = nil, difficulty: String? = nil) {
        self.id = id
        self.name = name
        self.race = race
        self.difficulty = difficulty
    }
}

public struct CampaignInitialEconomy: Codable, Equatable, Sendable {
    public let playerID: PlayerID
    public let minerals: Int
    public let gas: Int
    public let supplyCap: Int?

    public init(playerID: PlayerID, minerals: Int, gas: Int, supplyCap: Int? = nil) {
        self.playerID = playerID
        self.minerals = minerals
        self.gas = gas
        self.supplyCap = supplyCap
    }
}

public struct CampaignEntitySpawn: Codable, Equatable, Sendable {
    public let typeKey: String
    public let ownerID: PlayerID
    public let x: Int
    public let y: Int

    public init(typeKey: String, ownerID: PlayerID, x: Int, y: Int) {
        self.typeKey = typeKey
        self.ownerID = ownerID
        self.x = x
        self.y = y
    }

    public var position: GridPosition { GridPosition(x: x, y: y) }
}

public struct CampaignLevel: Codable, Equatable, Sendable {
    public let id: String
    public let name: String
    /// 相对 Data 目录的地图路径，如 "maps/test_map_06_mission01.json"。
    public let mapFile: String
    public let description: String
    public let humanPlayerID: PlayerID
    public let players: [CampaignPlayerConfig]
    public let initialResources: [CampaignInitialEconomy]
    public let initialUnits: [CampaignEntitySpawn]
    public let fogEnabled: Bool
    public let scenario: ScenarioDefinition

    public init(id: String, name: String, mapFile: String, description: String = "",
                humanPlayerID: PlayerID = 0,
                players: [CampaignPlayerConfig] = [],
                initialResources: [CampaignInitialEconomy] = [],
                initialUnits: [CampaignEntitySpawn] = [],
                fogEnabled: Bool = true,
                scenario: ScenarioDefinition) {
        self.id = id
        self.name = name
        self.mapFile = mapFile
        self.description = description
        self.humanPlayerID = humanPlayerID
        self.players = players
        self.initialResources = initialResources
        self.initialUnits = initialUnits
        self.fogEnabled = fogEnabled
        self.scenario = scenario
    }
}

public struct CampaignDefinition: Codable, Equatable, Sendable {
    public let id: String
    public let name: String
    public let version: Int
    public let levels: [CampaignLevel]

    public init(id: String, name: String, version: Int = 1,
                levels: [CampaignLevel]) {
        self.id = id
        self.name = name
        self.version = version
        self.levels = levels
    }
}

public enum CampaignError: Error, Equatable, CustomStringConvertible {
    case duplicateID(String)
    case unknownReference(String, String)
    case invalidDefinition(String)
    case invalidDifficulty(String)

    public var description: String {
        switch self {
        case .duplicateID(let id): return "战役 ID 重复: \(id)"
        case .unknownReference(let owner, let ref): return "\(owner) 引用了不存在的对象: \(ref)"
        case .invalidDefinition(let detail): return "战役定义非法: \(detail)"
        case .invalidDifficulty(let d): return "未知 AI 难度: \(d)"
        }
    }
}

/// 战役加载器：JSON 解码 → 结构校验 → 关卡/触发/目标引用校验。
public enum CampaignLoader {
    public static func loadCampaign(from url: URL, dataRoot: URL,
                                    catalog: ContentCatalog? = nil) throws -> CampaignDefinition {
        guard FileManager.default.fileExists(atPath: url.path) else {
            throw DataError.fileNotFound(url.path)
        }
        let data: Data
        do { data = try Data(contentsOf: url) }
        catch { throw DataError.readFailed(url.path) }
        return try loadCampaign(from: data, dataRoot: dataRoot,
                                sourceName: url.lastPathComponent, catalog: catalog)
    }

    public static func loadCampaign(from data: Data, dataRoot: URL,
                                    sourceName: String = "campaign",
                                    catalog: ContentCatalog? = nil) throws -> CampaignDefinition {
        let def: CampaignDefinition
        do { def = try JSONDecoder().decode(CampaignDefinition.self, from: data) }
        catch { throw DataError.decodeFailed("\(sourceName): \(error)") }
        try validate(def, dataRoot: dataRoot, catalog: catalog)
        return def
    }

    /// 校验战役定义；会实际加载每张地图以确认文件与出生点合法。
    public static func validate(_ def: CampaignDefinition,
                                dataRoot: URL,
                                catalog: ContentCatalog? = nil) throws {
        guard !def.id.isEmpty else { throw CampaignError.invalidDefinition("campaign.id 为空") }
        guard !def.levels.isEmpty else { throw CampaignError.invalidDefinition("levels 为空") }
        var levelIDs = Set<String>()
        for level in def.levels {
            guard levelIDs.insert(level.id).inserted else {
                throw CampaignError.duplicateID("level \(level.id)")
            }
            let playerIDs = Set(level.players.map { $0.id })
            guard playerIDs.contains(level.humanPlayerID) else {
                throw CampaignError.unknownReference("level \(level.id)",
                                                     "humanPlayerID \(level.humanPlayerID)")
            }
            for p in level.players {
                if let d = p.difficulty, AIDifficulty(rawValue: d) == nil {
                    throw CampaignError.invalidDifficulty(d)
                }
            }
            let mapURL = dataRoot.appendingPathComponent(level.mapFile)
            let loaded = try MapLoader.loadMap(from: mapURL)
            for spawn in loaded.metadata.spawns where !playerIDs.contains(spawn.playerID) {
                throw CampaignError.unknownReference("level \(level.id)",
                                                     "spawn.playerID \(spawn.playerID)")
            }
            for e in level.initialUnits {
                guard playerIDs.contains(e.ownerID) else {
                    throw CampaignError.unknownReference("level \(level.id)",
                                                         "initialUnits.ownerID \(e.ownerID)")
                }
                guard loaded.grid.isInBounds(e.position) else {
                    throw CampaignError.invalidDefinition(
                        "level \(level.id) initialUnits 坐标越界: \(e.position)")
                }
                if let catalog = catalog, catalog.unit(e.typeKey) == nil {
                    throw CampaignError.unknownReference("level \(level.id)",
                                                         "initialUnits.typeKey \(e.typeKey)")
                }
            }
            let scenario = level.scenario
            guard scenario.id == level.id else {
                throw CampaignError.invalidDefinition(
                    "level \(level.id) scenario.id 不一致: \(scenario.id)")
            }
            var objIDs = Set<String>()
            for obj in scenario.objectives {
                guard objIDs.insert(obj.id).inserted else {
                    throw CampaignError.duplicateID("objective \(obj.id)")
                }
            }
            var trigIDs = Set<String>()
            for trig in scenario.triggers {
                guard trigIDs.insert(trig.id).inserted else {
                    throw CampaignError.duplicateID("trigger \(trig.id)")
                }
                for action in trig.actions {
                    switch action {
                    case .completeObjective(let id), .failObjective(let id):
                        guard objIDs.contains(id) else {
                            throw CampaignError.unknownReference("trigger \(trig.id)",
                                                                 "objective \(id)")
                        }
                    case .spawnUnit(let typeKey, _, _):
                        if let catalog = catalog, catalog.unit(typeKey) == nil {
                            throw CampaignError.unknownReference("trigger \(trig.id)",
                                                                 "typeKey \(typeKey)")
                        }
                    default:
                        break
                    }
                }
                for cond in trig.conditions {
                    if case .objectiveCompleted(let id) = cond, !objIDs.contains(id) {
                        throw CampaignError.unknownReference("trigger \(trig.id)",
                                                             "objective \(id)")
                    }
                }
            }
        }
    }
}

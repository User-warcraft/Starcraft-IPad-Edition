import Foundation

// MARK: - 战役 JSON 扁平编码
// 使用 "type" + 命名字段，避免 Swift 枚举合成 Codable 的嵌套键格式，
// 便于手写战役 JSON、跨平台测试与存档兼容。编码字段顺序固定，保证确定性。

private enum CampaignField: String, CodingKey {
    case type
    case intervalTicks, offsetTicks
    case playerID, ownerID, region, filter, typeKey, count
    case minerals, gas, includeBuildings
    case ticks, mineralsAtLeast, gasAtLeast
    case key, value, id, position, text, holdTicks
    case atLeast
}

private struct CampaignCodingError: Error, CustomStringConvertible {
    let description: String
}

// MARK: - TriggerEvent

extension TriggerEvent {
    private static func typeName(_ e: TriggerEvent) -> String {
        switch e {
        case .onStart: return "onStart"
        case .onTick: return "onTick"
        case .unitEnteredRegion: return "unitEnteredRegion"
        case .unitDestroyed: return "unitDestroyed"
        case .resourcesReached: return "resourcesReached"
        case .unitCountReached: return "unitCountReached"
        }
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CampaignField.self)
        let type = try c.decode(String.self, forKey: .type)
        switch type {
        case "onStart":
            self = .onStart
        case "onTick":
            let interval = try c.decode(Int.self, forKey: .intervalTicks)
            let offset = try c.decodeIfPresent(Int.self, forKey: .offsetTicks) ?? 0
            self = .onTick(intervalTicks: interval, offsetTicks: offset)
        case "unitEnteredRegion":
            let pid = try c.decodeIfPresent(Int.self, forKey: .playerID)
            let region = try c.decode(MapRegion.self, forKey: .region)
            let filter = try c.decodeIfPresent(TriggerUnitFilter.self, forKey: .filter)
            self = .unitEnteredRegion(playerID: pid, region: region, filter: filter)
        case "unitDestroyed":
            let oid = try c.decodeIfPresent(Int.self, forKey: .ownerID)
            let key = try c.decodeIfPresent(String.self, forKey: .typeKey)
            self = .unitDestroyed(ownerID: oid, typeKey: key)
        case "resourcesReached":
            let pid = try c.decode(Int.self, forKey: .playerID)
            let m = try c.decodeIfPresent(Int.self, forKey: .minerals)
            let g = try c.decodeIfPresent(Int.self, forKey: .gas)
            self = .resourcesReached(playerID: pid, minerals: m, gas: g)
        case "unitCountReached":
            let pid = try c.decode(Int.self, forKey: .playerID)
            let count = try c.decode(Int.self, forKey: .count)
            let key = try c.decodeIfPresent(String.self, forKey: .typeKey)
            let inc = try c.decodeIfPresent(Bool.self, forKey: .includeBuildings) ?? true
            self = .unitCountReached(playerID: pid, count: count,
                                     typeKey: key, includeBuildings: inc)
        default:
            throw CampaignCodingError(description: "未知触发器事件类型: \(type)")
        }
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CampaignField.self)
        try c.encode(Self.typeName(self), forKey: .type)
        switch self {
        case .onStart:
            break
        case .onTick(let interval, let offset):
            try c.encode(interval, forKey: .intervalTicks)
            try c.encode(offset, forKey: .offsetTicks)
        case .unitEnteredRegion(let pid, let region, let filter):
            try c.encodeIfPresent(pid, forKey: .playerID)
            try c.encode(region, forKey: .region)
            try c.encodeIfPresent(filter, forKey: .filter)
        case .unitDestroyed(let oid, let key):
            try c.encodeIfPresent(oid, forKey: .ownerID)
            try c.encodeIfPresent(key, forKey: .typeKey)
        case .resourcesReached(let pid, let m, let g):
            try c.encode(pid, forKey: .playerID)
            try c.encodeIfPresent(m, forKey: .minerals)
            try c.encodeIfPresent(g, forKey: .gas)
        case .unitCountReached(let pid, let count, let key, let inc):
            try c.encode(pid, forKey: .playerID)
            try c.encode(count, forKey: .count)
            try c.encodeIfPresent(key, forKey: .typeKey)
            try c.encode(inc, forKey: .includeBuildings)
        }
    }
}

// MARK: - TriggerCondition

extension TriggerCondition {
    private static func typeName(_ c: TriggerCondition) -> String {
        switch c {
        case .timeAtLeast: return "timeAtLeast"
        case .playerResources: return "playerResources"
        case .unitCount: return "unitCount"
        case .flagEquals: return "flagEquals"
        case .objectiveCompleted: return "objectiveCompleted"
        case .allEnemiesDestroyed: return "allEnemiesDestroyed"
        case .positionVisible: return "positionVisible"
        }
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CampaignField.self)
        let type = try c.decode(String.self, forKey: .type)
        switch type {
        case "timeAtLeast":
            self = .timeAtLeast(ticks: try c.decode(UInt64.self, forKey: .ticks))
        case "playerResources":
            let pid = try c.decode(Int.self, forKey: .playerID)
            let m = try c.decodeIfPresent(Int.self, forKey: .mineralsAtLeast)
            let g = try c.decodeIfPresent(Int.self, forKey: .gasAtLeast)
            self = .playerResources(playerID: pid, mineralsAtLeast: m, gasAtLeast: g)
        case "unitCount":
            let pid = try c.decode(Int.self, forKey: .playerID)
            let n = try c.decode(Int.self, forKey: .atLeast)
            let key = try c.decodeIfPresent(String.self, forKey: .typeKey)
            let inc = try c.decodeIfPresent(Bool.self, forKey: .includeBuildings) ?? true
            self = .unitCount(playerID: pid, atLeast: n, typeKey: key,
                              includeBuildings: inc)
        case "flagEquals":
            let key = try c.decode(String.self, forKey: .key)
            let value = try c.decode(Int.self, forKey: .value)
            self = .flagEquals(key: key, value: value)
        case "objectiveCompleted":
            self = .objectiveCompleted(id: try c.decode(String.self, forKey: .id))
        case "allEnemiesDestroyed":
            self = .allEnemiesDestroyed(playerID: try c.decode(Int.self, forKey: .playerID))
        case "positionVisible":
            let pid = try c.decode(Int.self, forKey: .playerID)
            let p = try c.decode(GridPosition.self, forKey: .position)
            self = .positionVisible(playerID: pid, position: p)
        default:
            throw CampaignCodingError(description: "未知触发器条件类型: \(type)")
        }
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CampaignField.self)
        try c.encode(Self.typeName(self), forKey: .type)
        switch self {
        case .timeAtLeast(let ticks):
            try c.encode(ticks, forKey: .ticks)
        case .playerResources(let pid, let m, let g):
            try c.encode(pid, forKey: .playerID)
            try c.encodeIfPresent(m, forKey: .mineralsAtLeast)
            try c.encodeIfPresent(g, forKey: .gasAtLeast)
        case .unitCount(let pid, let n, let key, let inc):
            try c.encode(pid, forKey: .playerID)
            try c.encode(n, forKey: .atLeast)
            try c.encodeIfPresent(key, forKey: .typeKey)
            try c.encode(inc, forKey: .includeBuildings)
        case .flagEquals(let key, let value):
            try c.encode(key, forKey: .key)
            try c.encode(value, forKey: .value)
        case .objectiveCompleted(let id):
            try c.encode(id, forKey: .id)
        case .allEnemiesDestroyed(let pid):
            try c.encode(pid, forKey: .playerID)
        case .positionVisible(let pid, let p):
            try c.encode(pid, forKey: .playerID)
            try c.encode(p, forKey: .position)
        }
    }
}

// MARK: - TriggerAction

extension TriggerAction {
    private static func typeName(_ a: TriggerAction) -> String {
        switch a {
        case .setFlag: return "setFlag"
        case .grantResources: return "grantResources"
        case .spawnUnit: return "spawnUnit"
        case .message: return "message"
        case .completeObjective: return "completeObjective"
        case .failObjective: return "failObjective"
        case .declareVictory: return "declareVictory"
        case .declareDefeat: return "declareDefeat"
        case .revealRegion: return "revealRegion"
        }
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CampaignField.self)
        let type = try c.decode(String.self, forKey: .type)
        switch type {
        case "setFlag":
            self = .setFlag(key: try c.decode(String.self, forKey: .key),
                            value: try c.decode(Int.self, forKey: .value))
        case "grantResources":
            let pid = try c.decode(Int.self, forKey: .playerID)
            let m = try c.decode(Int.self, forKey: .minerals)
            let g = try c.decode(Int.self, forKey: .gas)
            self = .grantResources(playerID: pid, minerals: m, gas: g)
        case "spawnUnit":
            let key = try c.decode(String.self, forKey: .typeKey)
            let oid = try c.decode(Int.self, forKey: .ownerID)
            let p = try c.decode(GridPosition.self, forKey: .position)
            self = .spawnUnit(typeKey: key, ownerID: oid, position: p)
        case "message":
            self = .message(text: try c.decode(String.self, forKey: .text))
        case "completeObjective":
            self = .completeObjective(id: try c.decode(String.self, forKey: .id))
        case "failObjective":
            self = .failObjective(id: try c.decode(String.self, forKey: .id))
        case "declareVictory":
            self = .declareVictory(playerID: try c.decode(Int.self, forKey: .playerID))
        case "declareDefeat":
            self = .declareDefeat(playerID: try c.decode(Int.self, forKey: .playerID))
        case "revealRegion":
            let pid = try c.decode(Int.self, forKey: .playerID)
            let region = try c.decode(MapRegion.self, forKey: .region)
            self = .revealRegion(playerID: pid, region: region)
        default:
            throw CampaignCodingError(description: "未知触发器动作类型: \(type)")
        }
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CampaignField.self)
        try c.encode(Self.typeName(self), forKey: .type)
        switch self {
        case .setFlag(let key, let value):
            try c.encode(key, forKey: .key)
            try c.encode(value, forKey: .value)
        case .grantResources(let pid, let m, let g):
            try c.encode(pid, forKey: .playerID)
            try c.encode(m, forKey: .minerals)
            try c.encode(g, forKey: .gas)
        case .spawnUnit(let key, let oid, let p):
            try c.encode(key, forKey: .typeKey)
            try c.encode(oid, forKey: .ownerID)
            try c.encode(p, forKey: .position)
        case .message(let text):
            try c.encode(text, forKey: .text)
        case .completeObjective(let id):
            try c.encode(id, forKey: .id)
        case .failObjective(let id):
            try c.encode(id, forKey: .id)
        case .declareVictory(let pid):
            try c.encode(pid, forKey: .playerID)
        case .declareDefeat(let pid):
            try c.encode(pid, forKey: .playerID)
        case .revealRegion(let pid, let region):
            try c.encode(pid, forKey: .playerID)
            try c.encode(region, forKey: .region)
        }
    }
}

// MARK: - ObjectiveKind

extension ObjectiveKind {
    private static func typeName(_ k: ObjectiveKind) -> String {
        switch k {
        case .destroyAllOf: return "destroyAllOf"
        case .destroyUnitType: return "destroyUnitType"
        case .surviveTicks: return "surviveTicks"
        case .collectResources: return "collectResources"
        case .controlRegion: return "controlRegion"
        case .haveUnits: return "haveUnits"
        }
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CampaignField.self)
        let type = try c.decode(String.self, forKey: .type)
        switch type {
        case "destroyAllOf":
            self = .destroyAllOf(playerID: try c.decode(Int.self, forKey: .playerID))
        case "destroyUnitType":
            let pid = try c.decode(Int.self, forKey: .playerID)
            let key = try c.decode(String.self, forKey: .typeKey)
            let count = try c.decode(Int.self, forKey: .count)
            self = .destroyUnitType(playerID: pid, typeKey: key, count: count)
        case "surviveTicks":
            self = .surviveTicks(ticks: try c.decode(UInt64.self, forKey: .ticks))
        case "collectResources":
            let pid = try c.decode(Int.self, forKey: .playerID)
            let m = try c.decodeIfPresent(Int.self, forKey: .minerals)
            let g = try c.decodeIfPresent(Int.self, forKey: .gas)
            self = .collectResources(playerID: pid, minerals: m, gas: g)
        case "controlRegion":
            let pid = try c.decode(Int.self, forKey: .playerID)
            let region = try c.decode(MapRegion.self, forKey: .region)
            let hold = try c.decode(Int.self, forKey: .holdTicks)
            self = .controlRegion(playerID: pid, region: region, holdTicks: hold)
        case "haveUnits":
            let pid = try c.decode(Int.self, forKey: .playerID)
            let count = try c.decode(Int.self, forKey: .count)
            let key = try c.decodeIfPresent(String.self, forKey: .typeKey)
            let inc = try c.decodeIfPresent(Bool.self, forKey: .includeBuildings) ?? false
            self = .haveUnits(playerID: pid, count: count, typeKey: key,
                              includeBuildings: inc)
        default:
            throw CampaignCodingError(description: "未知任务目标类型: \(type)")
        }
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CampaignField.self)
        try c.encode(Self.typeName(self), forKey: .type)
        switch self {
        case .destroyAllOf(let pid):
            try c.encode(pid, forKey: .playerID)
        case .destroyUnitType(let pid, let key, let count):
            try c.encode(pid, forKey: .playerID)
            try c.encode(key, forKey: .typeKey)
            try c.encode(count, forKey: .count)
        case .surviveTicks(let ticks):
            try c.encode(ticks, forKey: .ticks)
        case .collectResources(let pid, let m, let g):
            try c.encode(pid, forKey: .playerID)
            try c.encodeIfPresent(m, forKey: .minerals)
            try c.encodeIfPresent(g, forKey: .gas)
        case .controlRegion(let pid, let region, let hold):
            try c.encode(pid, forKey: .playerID)
            try c.encode(region, forKey: .region)
            try c.encode(hold, forKey: .holdTicks)
        case .haveUnits(let pid, let count, let key, let inc):
            try c.encode(pid, forKey: .playerID)
            try c.encode(count, forKey: .count)
            try c.encodeIfPresent(key, forKey: .typeKey)
            try c.encode(inc, forKey: .includeBuildings)
        }
    }
}

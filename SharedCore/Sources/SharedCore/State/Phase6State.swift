import Foundation

// MARK: - Phase 6 战争迷雾与战役运行状态
// 全部为值类型；字典状态以自带稳定 ID 的有序数组编码，保证字节级确定性。

/// 单玩家战争迷雾状态。坐标按 (x, y) 升序存储。
public struct PlayerVisionState: Codable, Equatable, Sendable {
    public let playerID: PlayerID
    public var visibleCells: [GridPosition]
    public var exploredCells: [GridPosition]

    public init(playerID: PlayerID,
                visibleCells: [GridPosition] = [],
                exploredCells: [GridPosition] = []) {
        self.playerID = playerID
        self.visibleCells = PlayerVisionState.sortedUnique(visibleCells)
        self.exploredCells = PlayerVisionState.sortedUnique(exploredCells)
    }

    public func isVisible(_ p: GridPosition) -> Bool {
        return visibleCells.contains(p)
    }

    public func isExplored(_ p: GridPosition) -> Bool {
        return exploredCells.contains(p)
    }

    public mutating func reveal(_ cells: [GridPosition]) {
        var merged = exploredCells
        merged.append(contentsOf: cells)
        exploredCells = PlayerVisionState.sortedUnique(merged)
    }

    public static func sortedUnique(_ positions: [GridPosition]) -> [GridPosition] {
        var seen = Set<GridPosition>()
        var out: [GridPosition] = []
        for p in positions where seen.insert(p).inserted { out.append(p) }
        return out.sorted {
            if $0.x != $1.x { return $0.x < $1.x }
            return $0.y < $1.y
        }
    }
}

/// 矩形区域（含边界），用于触发器与任务目标。
public struct MapRegion: Codable, Equatable, Sendable {
    public let minX: Int
    public let minY: Int
    public let maxX: Int
    public let maxY: Int

    public init(minX: Int, minY: Int, maxX: Int, maxY: Int) {
        self.minX = min(minX, maxX)
        self.minY = min(minY, maxY)
        self.maxX = max(minX, maxX)
        self.maxY = max(minY, maxY)
    }

    public func contains(_ p: GridPosition) -> Bool {
        return p.x >= minX && p.x <= maxX && p.y >= minY && p.y <= maxY
    }

    /// 区域内全部格（按 (x, y) 升序）。
    public var cells: [GridPosition] {
        var out: [GridPosition] = []
        for y in minY...maxY {
            for x in minX...maxX {
                out.append(GridPosition(x: x, y: y))
            }
        }
        return out
    }
}

/// 单位筛选条件（触发器事件用）。
public struct TriggerUnitFilter: Codable, Equatable, Sendable {
    public let ownerID: PlayerID?
    public let typeKey: String?
    public let includeBuildings: Bool

    public init(ownerID: PlayerID? = nil, typeKey: String? = nil,
                includeBuildings: Bool = true) {
        self.ownerID = ownerID
        self.typeKey = typeKey
        self.includeBuildings = includeBuildings
    }

    public func matches(_ entity: Entity, catalog: ContentCatalog) -> Bool {
        if let ownerID = ownerID, entity.ownerID != ownerID { return false }
        if let typeKey = typeKey, entity.typeKey != typeKey { return false }
        if !includeBuildings, catalog.unit(entity.typeKey)?.isBuilding == true { return false }
        return true
    }
}

// MARK: - 触发器定义（事件 / 条件 / 动作）

public enum TriggerEvent: Codable, Equatable, Sendable {
    case onStart
    case onTick(intervalTicks: Int, offsetTicks: Int)
    case unitEnteredRegion(playerID: PlayerID?, region: MapRegion, filter: TriggerUnitFilter?)
    case unitDestroyed(ownerID: PlayerID?, typeKey: String?)
    case resourcesReached(playerID: PlayerID, minerals: Int?, gas: Int?)
    case unitCountReached(playerID: PlayerID, count: Int, typeKey: String?,
                          includeBuildings: Bool)
}

public enum TriggerCondition: Codable, Equatable, Sendable {
    case timeAtLeast(ticks: UInt64)
    case playerResources(playerID: PlayerID, mineralsAtLeast: Int?, gasAtLeast: Int?)
    case unitCount(playerID: PlayerID, atLeast: Int, typeKey: String?,
                   includeBuildings: Bool)
    case flagEquals(key: String, value: Int)
    case objectiveCompleted(id: String)
    case allEnemiesDestroyed(playerID: PlayerID)
    case positionVisible(playerID: PlayerID, position: GridPosition)
}

public enum TriggerAction: Codable, Equatable, Sendable {
    case setFlag(key: String, value: Int)
    case grantResources(playerID: PlayerID, minerals: Int, gas: Int)
    case spawnUnit(typeKey: String, ownerID: PlayerID, position: GridPosition)
    case message(text: String)
    case completeObjective(id: String)
    case failObjective(id: String)
    case declareVictory(playerID: PlayerID)
    case declareDefeat(playerID: PlayerID)
    case revealRegion(playerID: PlayerID, region: MapRegion)
}

public struct TriggerDefinition: Codable, Equatable, Sendable {
    public let id: String
    public let once: Bool
    public let event: TriggerEvent
    public let conditions: [TriggerCondition]
    public let actions: [TriggerAction]

    public init(id: String, once: Bool = true, event: TriggerEvent,
                conditions: [TriggerCondition] = [], actions: [TriggerAction] = []) {
        self.id = id
        self.once = once
        self.event = event
        self.conditions = conditions
        self.actions = actions
    }
}

// MARK: - 任务目标

public enum ObjectiveKind: Codable, Equatable, Sendable {
    /// 清除指定玩家的全部单位与建筑。
    case destroyAllOf(playerID: PlayerID)
    /// 累计摧毁指定玩家某类型单位达到 count。
    case destroyUnitType(playerID: PlayerID, typeKey: String, count: Int)
    /// 存活指定 tick 数。
    case surviveTicks(ticks: UInt64)
    /// 指定玩家当前持有资源达到阈值。
    case collectResources(playerID: PlayerID, minerals: Int?, gas: Int?)
    /// 指定玩家有单位持续停留在区域内 holdTicks 个 tick。
    case controlRegion(playerID: PlayerID, region: MapRegion, holdTicks: Int)
    /// 指定玩家拥有至少 count 个符合条件的单位。
    case haveUnits(playerID: PlayerID, count: Int, typeKey: String?,
                   includeBuildings: Bool)
}

public struct ObjectiveDefinition: Codable, Equatable, Sendable {
    public let id: String
    public let title: String
    public let kind: ObjectiveKind
    public let isRequired: Bool

    public init(id: String, title: String, kind: ObjectiveKind, isRequired: Bool = true) {
        self.id = id
        self.title = title
        self.kind = kind
        self.isRequired = isRequired
    }
}

public enum ObjectiveStatus: String, Codable, Equatable, Sendable {
    case active, completed, failed
}

public struct ObjectiveState: Codable, Equatable, Sendable {
    public let id: String
    public var status: ObjectiveStatus
    /// 累计进度（存活/控制区域 tick 数，或已摧毁数）。
    public var progress: UInt64
    public var completedAtTick: UInt64?

    public init(id: String, status: ObjectiveStatus = .active,
                progress: UInt64 = 0, completedAtTick: UInt64? = nil) {
        self.id = id
        self.status = status
        self.progress = progress
        self.completedAtTick = completedAtTick
    }
}

// MARK: - 场景定义与运行态

public struct ScenarioDefinition: Codable, Equatable, Sendable {
    public let id: String
    public let name: String
    public let humanPlayerID: PlayerID
    public let objectives: [ObjectiveDefinition]
    public let triggers: [TriggerDefinition]
    public let victoryMessage: String
    public let defeatMessage: String

    public init(id: String, name: String, humanPlayerID: PlayerID = 0,
                objectives: [ObjectiveDefinition] = [],
                triggers: [TriggerDefinition] = [],
                victoryMessage: String = "任务完成",
                defeatMessage: String = "任务失败") {
        self.id = id
        self.name = name
        self.humanPlayerID = humanPlayerID
        self.objectives = objectives
        self.triggers = triggers
        self.victoryMessage = victoryMessage
        self.defeatMessage = defeatMessage
    }

    public func objective(withID id: String) -> ObjectiveDefinition? {
        return objectives.first { $0.id == id }
    }
}

public enum ScenarioStatus: String, Codable, Equatable, Sendable {
    case running, victory, defeat
}

public struct ScenarioFlag: Codable, Equatable, Sendable {
    public let key: String
    public var value: Int

    public init(key: String, value: Int) {
        self.key = key
        self.value = value
    }
}

public struct ScenarioMessage: Codable, Equatable, Sendable {
    public let tick: UInt64
    public let text: String

    public init(tick: UInt64, text: String) {
        self.tick = tick
        self.text = text
    }
}

public struct ScenarioDestroyedCount: Codable, Equatable, Sendable {
    public let playerID: PlayerID
    public let typeKey: String
    public var count: Int

    public init(playerID: PlayerID, typeKey: String, count: Int = 0) {
        self.playerID = playerID
        self.typeKey = typeKey
        self.count = count
    }
}

/// 单个触发器的运行态。
public struct TriggerRuntimeState: Codable, Equatable, Sendable {
    public let triggerID: String
    public var firedCount: Int
    public var lastFiredTick: UInt64
    /// 已触发"进入区域"事件的单位 ID（升序去重）。
    public var enteredUnitIDs: [EntityID]

    public init(triggerID: String, firedCount: Int = 0,
                lastFiredTick: UInt64 = 0, enteredUnitIDs: [EntityID] = []) {
        self.triggerID = triggerID
        self.firedCount = firedCount
        self.lastFiredTick = lastFiredTick
        self.enteredUnitIDs = enteredUnitIDs.sorted()
    }
}

/// 战役关卡运行态（进入 GameState，随状态一起编码/存档/指纹比较）。
public struct ScenarioState: Codable, Equatable, Sendable {
    public let scenarioID: String
    public var status: ScenarioStatus
    /// 按 key 升序保存。
    public var flags: [ScenarioFlag]
    /// 按 triggerID 升序保存。
    public var triggerStates: [TriggerRuntimeState]
    /// 按 id 升序保存。
    public var objectives: [ObjectiveState]
    public var messages: [ScenarioMessage]
    /// 按 (playerID, typeKey) 升序保存。
    public var destroyedCounts: [ScenarioDestroyedCount]

    public init(scenarioID: String, status: ScenarioStatus = .running,
                flags: [ScenarioFlag] = [], triggerStates: [TriggerRuntimeState] = [],
                objectives: [ObjectiveState] = [], messages: [ScenarioMessage] = [],
                destroyedCounts: [ScenarioDestroyedCount] = []) {
        self.scenarioID = scenarioID
        self.status = status
        self.flags = flags.sorted { $0.key < $1.key }
        self.triggerStates = triggerStates.sorted { $0.triggerID < $1.triggerID }
        self.objectives = objectives.sorted { $0.id < $1.id }
        self.messages = messages
        self.destroyedCounts = destroyedCounts.sorted {
            if $0.playerID != $1.playerID { return $0.playerID < $1.playerID }
            return $0.typeKey < $1.typeKey
        }
    }

    public func flagValue(_ key: String) -> Int? {
        return flags.first { $0.key == key }?.value
    }

    public mutating func setFlag(_ key: String, value: Int) {
        if let idx = flags.firstIndex(where: { $0.key == key }) {
            flags[idx].value = value
        } else {
            flags.append(ScenarioFlag(key: key, value: value))
            flags.sort { $0.key < $1.key }
        }
    }

    public func objectiveState(_ id: String) -> ObjectiveState? {
        return objectives.first { $0.id == id }
    }

    public mutating func setObjective(_ state: ObjectiveState) {
        if let idx = objectives.firstIndex(where: { $0.id == state.id }) {
            objectives[idx] = state
        } else {
            objectives.append(state)
            objectives.sort { $0.id < $1.id }
        }
    }

    public func triggerState(_ id: String) -> TriggerRuntimeState {
        return triggerStates.first { $0.triggerID == id }
            ?? TriggerRuntimeState(triggerID: id)
    }

    public mutating func updateTriggerState(_ state: TriggerRuntimeState) {
        if let idx = triggerStates.firstIndex(where: { $0.triggerID == state.triggerID }) {
            triggerStates[idx] = state
        } else {
            triggerStates.append(state)
            triggerStates.sort { $0.triggerID < $1.triggerID }
        }
    }

    public func destroyedCount(playerID: PlayerID, typeKey: String) -> Int {
        return destroyedCounts.first { $0.playerID == playerID && $0.typeKey == typeKey }?.count ?? 0
    }

    public mutating func addDestroyed(playerID: PlayerID, typeKey: String, count: Int = 1) {
        guard count > 0 else { return }
        if let idx = destroyedCounts.firstIndex(where: {
            $0.playerID == playerID && $0.typeKey == typeKey
        }) {
            destroyedCounts[idx].count += count
        } else {
            destroyedCounts.append(ScenarioDestroyedCount(playerID: playerID,
                                                          typeKey: typeKey, count: count))
            destroyedCounts.sort {
                if $0.playerID != $1.playerID { return $0.playerID < $1.playerID }
                return $0.typeKey < $1.typeKey
            }
        }
    }

    public mutating func appendMessage(tick: UInt64, text: String) {
        messages.append(ScenarioMessage(tick: tick, text: text))
    }
}

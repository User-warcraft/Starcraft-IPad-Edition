import Foundation

/// 模拟的完整状态。所有字段都是值类型，便于快照/重置/确定性比较。
/// Phase 1 只包含最小字段：tick 编号、玩家、实体、下一个实体 ID。
/// Phase 2 增量扩展：地图、移动状态、经济状态（均带默认值，不破坏 Phase 1 初始化器）。
public struct GameState: Equatable, Sendable {
    /// 当前 tick 编号，从 0 开始。
    public internal(set) var tick: UInt64
    public internal(set) var players: [Player]
    public internal(set) var entities: [Entity]
    /// 单调递增的实体 ID 分配器，保证确定性。
    public internal(set) var nextEntityID: EntityID

    // MARK: - Phase 2 新增字段

    /// 当前地图（值类型）。Phase 1 路径下为 nil，不影响既有行为。
    public internal(set) var map: GridMap?
    /// 实体移动状态，按实体 ID 存储。
    public internal(set) var movements: [EntityID: MovementState]
    /// 玩家经济状态，按玩家 ID 存储。
    public internal(set) var economies: [PlayerID: PlayerEconomy]

    // MARK: - Phase 3 新增字段（均为有序编码，不破坏 Phase 1/2 初始化器）

    /// 实体生命/护盾/能量/状态计时。
    public internal(set) var vitals: [EntityID: EntityVitals]
    /// 地图资源节点（矿物/气体）。
    public internal(set) var resourceNodes: [ResourceNode]
    /// 工人采集状态。
    public internal(set) var workerStates: [EntityID: WorkerState]
    /// 生产/建造进度，按生产建筑（或建造中建筑）ID 存储。
    public internal(set) var productionStates: [EntityID: ProductionState]
    /// 科技研究进度，按玩家 ID 存储。
    public internal(set) var researchStates: [PlayerID: ResearchState]
    /// 已完成升级/科技，按玩家 ID 存储。
    public internal(set) var techStates: [PlayerID: PlayerTechState]
    /// 攻击命令，按攻击者 ID 存储。
    public internal(set) var combatOrders: [EntityID: CombatOrder]
    /// 资源节点 ID 分配器。
    public internal(set) var nextResourceNodeID: UInt64

    // MARK: - Phase 4 新增字段

    /// 地图特殊规则（nil 时使用 MapRules.default，不破坏 Phase 1–3 初始化器）。
    public internal(set) var mapRules: MapRules?
    /// 运输工具装载状态，按运输单位 ID 有序编码。
    public internal(set) var transports: [EntityID: TransportState]

    // MARK: - Phase 5 新增字段

    /// AI 玩家决策状态，按 playerID 有序编码（不启用 AI 时为空）。
    public internal(set) var aiStates: [PlayerID: AIPlayerState]

    // MARK: - Phase 6 新增字段

    /// 是否启用战争迷雾（默认关闭，战役加载时开启）。
    public internal(set) var fogEnabled: Bool
    /// 每玩家可见格/已探索格，按 playerID 有序编码。
    public internal(set) var visionStates: [PlayerID: PlayerVisionState]
    /// 战役关卡运行态（非战役对局为 nil）。
    public internal(set) var scenarioState: ScenarioState?

    /// 自定义 CodingKeys：字典字段以有序数组编码（键嵌入值对象），
    /// 避免 JSONEncoder 对整数键字典编码为顺序不定的键值交替数组而破坏确定性。
    private enum CodingKeys: String, CodingKey {
        case tick, players, entities, nextEntityID, map, resourceNodes, nextResourceNodeID
        case mapRules
        case movementsArray = "movements"
        case economiesArray = "economies"
        case vitalsArray = "vitals"
        case workerStatesArray = "workerStates"
        case productionStatesArray = "productionStates"
        case researchStatesArray = "researchStates"
        case techStatesArray = "techStates"
        case combatOrdersArray = "combatOrders"
        case transportsArray = "transports"
        case aiStatesArray = "aiStates"
        case fogEnabled, scenarioState
        case visionStatesArray = "visionStates"
    }

    /// 初始化器：Phase 2/3 新增字段均有默认值，旧调用方式不变。
    public init(
        players: [Player],
        entities: [Entity] = [],
        tick: UInt64 = 0,
        map: GridMap? = nil,
        movements: [EntityID: MovementState] = [:],
        economies: [PlayerID: PlayerEconomy] = [:],
        vitals: [EntityID: EntityVitals] = [:],
        resourceNodes: [ResourceNode] = [],
        workerStates: [EntityID: WorkerState] = [:],
        productionStates: [EntityID: ProductionState] = [:],
        researchStates: [PlayerID: ResearchState] = [:],
        techStates: [PlayerID: PlayerTechState] = [:],
        combatOrders: [EntityID: CombatOrder] = [:],
        nextResourceNodeID: UInt64 = 1,
        mapRules: MapRules? = nil,
        transports: [EntityID: TransportState] = [:],
        aiStates: [PlayerID: AIPlayerState] = [:],
        fogEnabled: Bool = false,
        visionStates: [PlayerID: PlayerVisionState] = [:],
        scenarioState: ScenarioState? = nil
    ) {
        self.tick = tick
        self.players = players
        self.entities = entities
        let maxID = entities.map { $0.id }.max() ?? 0
        self.nextEntityID = maxID + 1
        self.map = map
        self.movements = movements
        self.economies = economies
        self.vitals = vitals
        self.resourceNodes = resourceNodes
        self.workerStates = workerStates
        self.productionStates = productionStates
        self.researchStates = researchStates
        self.techStates = techStates
        self.combatOrders = combatOrders
        self.nextResourceNodeID = max(nextResourceNodeID,
                                      resourceNodes.map { $0.id + 1 }.max() ?? 1)
        self.mapRules = mapRules
        self.transports = transports
        self.aiStates = aiStates
        self.fogEnabled = fogEnabled
        self.visionStates = visionStates
        self.scenarioState = scenarioState
    }

    /// 创建一个实体并返回其 ID。ID 分配确定（按调用顺序递增）。
    @discardableResult
    public mutating func addEntity(typeKey: String, ownerID: PlayerID, position: GridPosition) -> EntityID {
        let id = nextEntityID
        nextEntityID += 1
        let entity = Entity(id: id, typeKey: typeKey, ownerID: ownerID, position: position)
        entities.append(entity)
        return id
    }

    /// 以指定 ID 插入实体（建造预分配 ID 完成时使用），并同步 ID 分配器。
    @discardableResult
    public mutating func insertEntity(id: EntityID, typeKey: String,
                                      ownerID: PlayerID, position: GridPosition) -> EntityID {
        guard entity(withID: id) == nil else { return nextEntityID }
        entities.append(Entity(id: id, typeKey: typeKey, ownerID: ownerID, position: position))
        nextEntityID = max(nextEntityID, id + 1)
        return id
    }

    public func entity(withID id: EntityID) -> Entity? {
        return entities.first { $0.id == id }
    }

    public func player(withID id: PlayerID) -> Player? {
        return players.first { $0.id == id }
    }

    /// 更新实体位置（移动系统在 tick 内调用）。不存在则忽略。
    public mutating func setEntityPosition(_ id: EntityID, to position: GridPosition) {
        guard let idx = entities.firstIndex(where: { $0.id == id }) else { return }
        let old = entities[idx]
        entities[idx] = Entity(id: old.id, typeKey: old.typeKey,
                               ownerID: old.ownerID, position: position)
    }

    /// 切换实体归属（Mind Control），保持 ID/类型/位置不变。
    public mutating func setEntityOwner(_ id: EntityID, to ownerID: PlayerID) {
        guard let idx = entities.firstIndex(where: { $0.id == id }) else { return }
        let old = entities[idx]
        entities[idx] = Entity(id: old.id, typeKey: old.typeKey,
                               ownerID: ownerID, position: old.position)
    }

    /// 切换实体类型键（如攻城坦克模式切换），保持 ID/归属/位置不变。
    public mutating func setEntityTypeKey(_ id: EntityID, to typeKey: String) {
        guard let idx = entities.firstIndex(where: { $0.id == id }) else { return }
        let old = entities[idx]
        entities[idx] = Entity(id: old.id, typeKey: typeKey,
                               ownerID: old.ownerID, position: old.position)
    }

    // MARK: - Phase 3 辅助方法

    public mutating func addResourceNode(kind: ResourceKind, position: GridPosition, remaining: Int) -> UInt64 {
        let id = nextResourceNodeID
        nextResourceNodeID += 1
        resourceNodes.append(ResourceNode(id: id, kind: kind, position: position, remaining: remaining))
        return id
    }

    public func resourceNode(withID id: UInt64) -> ResourceNode? {
        return resourceNodes.first { $0.id == id }
    }

    public func techState(for playerID: PlayerID) -> PlayerTechState {
        return techStates[playerID] ?? PlayerTechState(playerID: playerID)
    }

    /// 移除实体及其全部关联状态（死亡清理）。
    public mutating func removeEntity(_ id: EntityID) {
        entities.removeAll { $0.id == id }
        movements.removeValue(forKey: id)
        vitals.removeValue(forKey: id)
        workerStates.removeValue(forKey: id)
        productionStates.removeValue(forKey: id)
        combatOrders.removeValue(forKey: id)
        transports.removeValue(forKey: id)
    }

    /// 当前生效的地图规则（nil 时取默认规则）。
    public var activeMapRules: MapRules {
        return mapRules ?? .default
    }

    // MARK: - 确定性 Codable

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        tick = try c.decode(UInt64.self, forKey: .tick)
        players = try c.decode([Player].self, forKey: .players)
        entities = try c.decode([Entity].self, forKey: .entities)
        nextEntityID = try c.decode(EntityID.self, forKey: .nextEntityID)
        map = try c.decodeIfPresent(GridMap.self, forKey: .map)
        resourceNodes = try c.decodeIfPresent([ResourceNode].self, forKey: .resourceNodes) ?? []
        nextResourceNodeID = try c.decodeIfPresent(UInt64.self, forKey: .nextResourceNodeID) ?? 1
        mapRules = try c.decodeIfPresent(MapRules.self, forKey: .mapRules)
        var tr: [EntityID: TransportState] = [:]
        for t in (try c.decodeIfPresent([TransportState].self, forKey: .transportsArray) ?? []) {
            tr[t.transportID] = t
        }
        transports = tr

        var mv: [EntityID: MovementState] = [:]
        for m in (try c.decode([MovementState].self, forKey: .movementsArray)) {
            mv[m.entityID] = m
        }
        movements = mv

        var eco: [PlayerID: PlayerEconomy] = [:]
        for e in (try c.decode([PlayerEconomy].self, forKey: .economiesArray)) {
            eco[e.playerID] = e
        }
        economies = eco

        var vit: [EntityID: EntityVitals] = [:]
        for v in (try c.decodeIfPresent([EntityVitals].self, forKey: .vitalsArray) ?? []) {
            vit[v.entityID] = v
        }
        vitals = vit

        var workers: [EntityID: WorkerState] = [:]
        for w in (try c.decodeIfPresent([WorkerState].self, forKey: .workerStatesArray) ?? []) {
            workers[w.entityID] = w
        }
        workerStates = workers

        var prod: [EntityID: ProductionState] = [:]
        for p in (try c.decodeIfPresent([ProductionState].self, forKey: .productionStatesArray) ?? []) {
            prod[p.buildingID] = p
        }
        productionStates = prod

        var research: [PlayerID: ResearchState] = [:]
        for r in (try c.decodeIfPresent([ResearchState].self, forKey: .researchStatesArray) ?? []) {
            research[r.playerID] = r
        }
        researchStates = research

        var tech: [PlayerID: PlayerTechState] = [:]
        for t in (try c.decodeIfPresent([PlayerTechState].self, forKey: .techStatesArray) ?? []) {
            tech[t.playerID] = t
        }
        techStates = tech

        var orders: [EntityID: CombatOrder] = [:]
        for o in (try c.decodeIfPresent([CombatOrder].self, forKey: .combatOrdersArray) ?? []) {
            orders[o.entityID] = o
        }
        combatOrders = orders

        var ai: [PlayerID: AIPlayerState] = [:]
        for a in (try c.decodeIfPresent([AIPlayerState].self, forKey: .aiStatesArray) ?? []) {
            ai[a.playerID] = a
        }
        aiStates = ai

        fogEnabled = try c.decodeIfPresent(Bool.self, forKey: .fogEnabled) ?? false
        scenarioState = try c.decodeIfPresent(ScenarioState.self, forKey: .scenarioState)
        var vision: [PlayerID: PlayerVisionState] = [:]
        for v in (try c.decodeIfPresent([PlayerVisionState].self,
                                        forKey: .visionStatesArray) ?? []) {
            vision[v.playerID] = v
        }
        visionStates = vision
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(tick, forKey: .tick)
        try c.encode(players, forKey: .players)
        try c.encode(entities, forKey: .entities)
        try c.encode(nextEntityID, forKey: .nextEntityID)
        try c.encode(map, forKey: .map)
        try c.encode(resourceNodes, forKey: .resourceNodes)
        try c.encode(nextResourceNodeID, forKey: .nextResourceNodeID)
        try c.encodeIfPresent(mapRules, forKey: .mapRules)
        // 按值自带的 ID 升序编码为数组，保证字节级确定性。
        // 用值 ID 而非字典键排序：不依赖"键==值ID"的隐含约束，更健壮。
        let mv = movements.values.sorted { $0.entityID < $1.entityID }
        try c.encode(mv, forKey: .movementsArray)
        let eco = economies.values.sorted { $0.playerID < $1.playerID }
        try c.encode(eco, forKey: .economiesArray)
        let vit = vitals.values.sorted { $0.entityID < $1.entityID }
        try c.encode(vit, forKey: .vitalsArray)
        let workers = workerStates.values.sorted { $0.entityID < $1.entityID }
        try c.encode(workers, forKey: .workerStatesArray)
        let prod = productionStates.values.sorted { $0.buildingID < $1.buildingID }
        try c.encode(prod, forKey: .productionStatesArray)
        let research = researchStates.values.sorted { $0.playerID < $1.playerID }
        try c.encode(research, forKey: .researchStatesArray)
        let tech = techStates.values.sorted { $0.playerID < $1.playerID }
        try c.encode(tech, forKey: .techStatesArray)
        let orders = combatOrders.values.sorted { $0.entityID < $1.entityID }
        try c.encode(orders, forKey: .combatOrdersArray)
        let tr = transports.values.sorted { $0.transportID < $1.transportID }
        try c.encode(tr, forKey: .transportsArray)
        let ai = aiStates.values.sorted { $0.playerID < $1.playerID }
        try c.encode(ai, forKey: .aiStatesArray)
        try c.encode(fogEnabled, forKey: .fogEnabled)
        try c.encodeIfPresent(scenarioState, forKey: .scenarioState)
        let vision = visionStates.values.sorted { $0.playerID < $1.playerID }
        try c.encode(vision, forKey: .visionStatesArray)
    }
}

extension GameState: Codable {}

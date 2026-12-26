import Foundation

/// JSON 地图传输对象。行优先地形字符串数组 + 稀疏覆盖项。
/// fields:
///   name          - 地图名（可读）
///   width/height  - 网格尺寸
///   tileWorldSize - 每格世界单位（可选，默认 1.0）
///   defaultTerrain- 未显式指定的格使用的基础地形（可选，默认 plain）
///   cells         - 完整地形数组（可选）；若提供，长度必须 = width*height
///   overrides     - 稀疏覆盖 [{"x","y","terrain"}]（可选）；在 cells/default 之上应用
struct MapFileDTO: Codable {
    let name: String?
    let width: Int
    let height: Int
    let tileWorldSize: Double?
    let defaultTerrain: String?
    let cells: [String]?
    let overrides: [MapOverrideDTO]?
    let rules: MapRuleDTO?
    let metadata: MapMetadataDTO?
}

struct MapOverrideDTO: Codable {
    let x: Int
    let y: Int
    let terrain: String
}

/// 自定义地图元数据 JSON 传输对象（Phase 6；全部可选）。
struct MapMetadataDTO: Codable {
    let description: String?
    let spawns: [MapSpawnDTO]?
    let minerals: [MapResourceDTO]?
    let gases: [MapResourceDTO]?
}

struct MapSpawnDTO: Codable {
    let playerID: Int
    let x: Int
    let y: Int
    let race: String?
}

struct MapResourceDTO: Codable {
    let x: Int
    let y: Int
    let remaining: Int?
}

/// 地图特殊规则 JSON 传输对象（Phase 4；所有字段可选）。
struct MapRuleDTO: Codable {
    let highGroundSightBonus: Int?
    let highGroundRangeBonus: Int?
    let meleeElevationBlock: Bool?
    let cliffBlocksGroundMovement: Bool?
    let ramps: [[Int]]?
    let creepCells: [[Int]]?
    let creepSpeedMultiplier: Double?
    let splashFriendlyFire: Bool?
    let highGroundDamageBonus: Double?
    let detectionRangeBonus: Int?
}

/// 加载后的地图及其元信息。
public struct LoadedMap: Equatable, Sendable {
    public let name: String
    public let grid: GridMap
    /// 地图特殊规则（Phase 4；缺省为 MapRules.default）。
    public let rules: MapRules
    /// 地图元数据（Phase 6：出生点、资源锚点、描述）。
    public let metadata: MapMetadata

    public init(name: String, grid: GridMap, rules: MapRules = .default,
                metadata: MapMetadata = .empty) {
        self.name = name
        self.grid = grid
        self.rules = rules
        self.metadata = metadata
    }
}

/// 地图加载器：从 JSON 读取 → 解码 → 校验 → 构造 GridMap。
/// 非法地图给出明确错误（DataError），与 Phase 1 数据系统风格一致。
public enum MapLoader {
    /// 从 URL 加载地图并校验。
    public static func loadMap(from url: URL) throws -> LoadedMap {
        guard FileManager.default.fileExists(atPath: url.path) else {
            throw DataError.fileNotFound(url.path)
        }
        let data: Data
        do {
            data = try Data(contentsOf: url)
        } catch {
            throw DataError.readFailed(url.path)
        }
        return try loadMap(from: data, sourceName: url.lastPathComponent)
    }

    /// 从内存数据加载（便于单元测试非法输入，不依赖磁盘）。
    public static func loadMap(from data: Data, sourceName: String = "map") throws -> LoadedMap {
        let dto: MapFileDTO
        do {
            dto = try JSONDecoder().decode(MapFileDTO.self, from: data)
        } catch {
            throw DataError.decodeFailed("\(sourceName): \(error)")
        }
        return try buildMap(from: dto, sourceName: sourceName)
    }

    private static func buildMap(from dto: MapFileDTO, sourceName: String) throws -> LoadedMap {
        guard dto.width > 0, dto.height > 0 else {
            throw DataError.validationFailed("地图尺寸必须为正: \(dto.width)x\(dto.height)")
        }
        let expected = dto.width * dto.height

        let tileSize = dto.tileWorldSize ?? 1.0
        guard tileSize.isFinite, tileSize > 0 else {
            throw DataError.validationFailed("tileWorldSize 非法: \(tileSize)")
        }

        let baseName = dto.defaultTerrain ?? "plain"
        guard let baseTerrain = TerrainType(rawValue: baseName) else {
            throw DataError.validationFailed("未知地形类型: \(baseName)")
        }

        // 基础地形数组：优先用完整 cells，否则用 default 填充。
        var cells: [TerrainType]
        if let rawCells = dto.cells {
            guard rawCells.count == expected else {
                throw DataError.validationFailed(
                    "cells 数量不匹配: 期望 \(expected)，实际 \(rawCells.count)")
            }
            cells = []
            cells.reserveCapacity(expected)
            for (idx, raw) in rawCells.enumerated() {
                guard let t = TerrainType(rawValue: raw) else {
                    throw DataError.validationFailed("cells[\(idx)] 未知地形类型: \(raw)")
                }
                cells.append(t)
            }
        } else {
            cells = Array(repeating: baseTerrain, count: expected)
        }

        // 稀疏覆盖：逐项校验坐标与地形值。
        if let overrides = dto.overrides {
            for (idx, o) in overrides.enumerated() {
                guard o.x >= 0, o.x < dto.width, o.y >= 0, o.y < dto.height else {
                    throw DataError.validationFailed(
                        "overrides[\(idx)] 坐标越界: (\(o.x), \(o.y))")
                }
                guard let t = TerrainType(rawValue: o.terrain) else {
                    throw DataError.validationFailed(
                        "overrides[\(idx)] 未知地形类型: \(o.terrain)")
                }
                cells[o.y * dto.width + o.x] = t
            }
        }

        let grid: GridMap
        do {
            grid = try GridMap(width: dto.width, height: dto.height,
                               tileWorldSize: tileSize, cells: cells)
        } catch let e as MapError {
            throw DataError.validationFailed(e.description)
        }

        let rules = try buildRules(from: dto.rules, width: dto.width, height: dto.height)
        let metadata = try buildMetadata(from: dto.metadata, width: dto.width, height: dto.height)
        let name = dto.name ?? sourceName
        return LoadedMap(name: name, grid: grid, rules: rules, metadata: metadata)
    }

    private static func buildMetadata(
        from dto: MapMetadataDTO?,
        width: Int,
        height: Int
    ) throws -> MapMetadata {
        guard let dto = dto else { return .empty }
        var spawns: [PlayerSpawn] = []
        var seenPlayers = Set<PlayerID>()
        if let rawSpawns = dto.spawns {
            for (idx, s) in rawSpawns.enumerated() {
                let p = GridPosition(x: s.x, y: s.y)
                guard p.x >= 0, p.x < width, p.y >= 0, p.y < height else {
                    throw DataError.validationFailed("metadata.spawns[\(idx)] 坐标越界: (\(p.x), \(p.y))")
                }
                guard s.playerID >= 0, seenPlayers.insert(s.playerID).inserted else {
                    throw DataError.validationFailed("metadata.spawns[\(idx)] playerID 非法或重复: \(s.playerID)")
                }
                var race: Race? = nil
                if let rawRace = s.race {
                    guard let r = Race(rawValue: rawRace) else {
                        throw DataError.validationFailed("metadata.spawns[\(idx)] 未知种族: \(rawRace)")
                    }
                    race = r
                }
                spawns.append(PlayerSpawn(playerID: s.playerID, position: p, race: race))
            }
        }

        var resources: [MapResourceAnchor] = []
        func appendResources(_ raw: [MapResourceDTO]?, kind: ResourceKind, field: String) throws {
            guard let raw = raw else { return }
            for (idx, r) in raw.enumerated() {
                let p = GridPosition(x: r.x, y: r.y)
                guard p.x >= 0, p.x < width, p.y >= 0, p.y < height else {
                    throw DataError.validationFailed("\(field)[\(idx)] 坐标越界: (\(p.x), \(p.y))")
                }
                let remaining = r.remaining ?? (kind == .mineral ? 1500 : 2500)
                guard remaining > 0 else {
                    throw DataError.validationFailed("\(field)[\(idx)] remaining 必须为正")
                }
                resources.append(MapResourceAnchor(kind: kind, position: p, remaining: remaining))
            }
        }
        try appendResources(dto.minerals, kind: .mineral, field: "metadata.minerals")
        try appendResources(dto.gases, kind: .gas, field: "metadata.gases")
        return MapMetadata(description: dto.description ?? "",
                           spawns: spawns, resources: resources)
    }

    private static func buildRules(
        from dto: MapRuleDTO?,
        width: Int,
        height: Int
    ) throws -> MapRules {
        guard let dto = dto else { return .default }
        func parsePoints(_ raw: [[Int]]?, field: String) throws -> [GridPosition] {
            guard let raw = raw else { return [] }
            var result: [GridPosition] = []
            for (idx, pair) in raw.enumerated() {
                guard pair.count == 2 else {
                    throw DataError.validationFailed("\(field)[\(idx)] 必须为 [x, y]")
                }
                let p = GridPosition(x: pair[0], y: pair[1])
                guard p.x >= 0, p.x < width, p.y >= 0, p.y < height else {
                    throw DataError.validationFailed("\(field)[\(idx)] 坐标越界: (\(p.x), \(p.y))")
                }
                result.append(p)
            }
            return result
        }
        return MapRules(
            highGroundSightBonus: dto.highGroundSightBonus ?? 1,
            highGroundRangeBonus: dto.highGroundRangeBonus ?? 1,
            meleeElevationBlock: dto.meleeElevationBlock ?? true,
            cliffBlocksGroundMovement: dto.cliffBlocksGroundMovement ?? true,
            ramps: try parsePoints(dto.ramps, field: "rules.ramps"),
            creepCells: try parsePoints(dto.creepCells, field: "rules.creepCells"),
            creepSpeedMultiplier: dto.creepSpeedMultiplier ?? 1.25,
            splashFriendlyFire: dto.splashFriendlyFire ?? false,
            highGroundDamageBonus: dto.highGroundDamageBonus ?? 0.0,
            detectionRangeBonus: dto.detectionRangeBonus ?? 0
        )
    }
}

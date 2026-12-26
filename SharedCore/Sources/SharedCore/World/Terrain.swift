import Foundation

/// 基础地形类型。数据驱动（值来自 JSON 的 rawValue），与模拟逻辑分离。
/// Phase 2 只定义数据结构与通行性；完整战争迷雾、高低地战斗加成留给 Phase 3+。
public enum TerrainType: String, Codable, Equatable, Sendable, CaseIterable {
    case plain        // 平地，可通行
    case lowGround    // 低地，可通行
    case highGround   // 高地，可通行（预留视野/战斗加成）
    case water        // 水，不可通行
    case wall         // 墙/障碍，不可通行

    /// 该地形是否允许单位通行。纯数据查询，不依赖地图实例。
    public var isPassable: Bool {
        switch self {
        case .plain, .lowGround, .highGround:
            return true
        case .water, .wall:
            return false
        }
    }

    /// 高度等级：用于后续高低地机制（视野、命中/伤害加成）。
    /// Phase 2 仅提供数据结构，不参与任何战斗计算。
    public var elevation: Int {
        switch self {
        case .highGround: return 1
        case .plain, .lowGround: return 0
        case .water, .wall: return 0
        }
    }
}

/// 视野_info 预留结构：Phase 2 只定义字段，不接入模拟。
/// 用途：后续战争迷雾（sight radius）、高低地视野加成。
public struct TerrainVisionInfo: Codable, Equatable, Sendable {
    public let baseSightBonus: Int       // 站在该地形上的视野加成
    public let blocksLineOfSight: Bool  // 是否阻挡视线

    public init(baseSightBonus: Int, blocksLineOfSight: Bool) {
        self.baseSightBonus = baseSightBonus
        self.blocksLineOfSight = blocksLineOfSight
    }

    /// 从地形类型派生默认视野属性。这是未来机制的扩展点，Phase 2 未被模拟调用。
    public static func `default`(for terrain: TerrainType) -> TerrainVisionInfo {
        switch terrain {
        case .highGround:
            return TerrainVisionInfo(baseSightBonus: 1, blocksLineOfSight: false)
        case .wall:
            return TerrainVisionInfo(baseSightBonus: 0, blocksLineOfSight: true)
        case .water:
            return TerrainVisionInfo(baseSightBonus: 0, blocksLineOfSight: false)
        case .plain, .lowGround:
            return TerrainVisionInfo(baseSightBonus: 0, blocksLineOfSight: false)
        }
    }
}

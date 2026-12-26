# Phase 2 架构说明 — 基础 RTS 世界系统

> 文档版本：v1.0
> 生成日期：2026-12-13
> 状态：**已实现并在 Windows Swift 6.4.3 实测通过**（74 tests, 0 failures）
> 适用：SharedCore 唯一核心；本阶段不引入任何 Apple UI/渲染框架，不写游戏产品代码

## 1. 本阶段目标与边界

把 Phase 1 的固定步长框架扩展为具备**地图、地形、实体空间、玩家经济、基础移动、网格寻路**的 RTS 世界系统。严格不做：完整三族单位/建筑、战斗/伤害/护甲、科技树、AI、战争迷雾、触发器、原版素材、完整渲染。

## 2. 新增模块（均在 `SharedCore/Sources/SharedCore/`）

| 目录 | 文件 | 职责 |
|---|---|---|
| `World/` | `Terrain.swift` | `TerrainType`（plain/low/high/water/wall）、通行性、高度等级；`TerrainVisionInfo` 视野扩展点（Phase 2 仅数据结构，不接入模拟） |
| `World/` | `GridMap.swift` | 网格地图（行优先 `[TerrainType]`）、`WorldPosition`、网格↔世界坐标转换、边界检查、`setTerrain`、`reset`（复原加载快照，不重建结构） |
| `World/` | `Spatial.swift` | `Footprint`（单位 1x1、建筑可配置）、`EntityPlacement`、`SpatialSystem`（界内/地形通行/占格碰撞），纯函数 |
| `World/` | `MapLoader.swift` | JSON 地图 DTO（`cells` 全量 + `overrides` 稀疏覆盖）、校验、`DataError` 明确错误报告 |
| `Economy/` | `Economy.swift` | `Resources`、`PlayerEconomy`、`EconomySystem`（add/spend/consumeSupply/releaseSupply/setSupplyCap），不足拒绝且原子 |
| `Movement/` | `MovementState.swift` | `MoveStatus` 状态机、`MovementState`（当前格/路径/速度/进度）、`MoveResult` |
| `Movement/` | `MovementSystem.swift` | 下发移动命令（调用寻路）+ 按 tick 推进；逐格检查地形与占格冲突；与渲染帧率无关 |
| `Pathfinding/` | `Pathfinder.swift` | `PathFinding` 协议（可替换）、`GridPathfinder` BFS 4 邻域实现；障碍/不可通行/无路径明确返回 |

## 3. 对 Phase 1 类型的增量扩展（不破坏既有签名）

- `GridPosition`：新增 `Hashable` conformance（用于占格集合去重）。不改变 Equatable/Codable 行为。
- `GameState`：新增 `map: GridMap?`、`movements: [EntityID: MovementState]`、`economies: [PlayerID: PlayerEconomy]`。原 `init(players:entities:tick:)` 调用方式不变（新字段有默认值）。新增 `setEntityPosition(_:to:)`。
- `Simulation`：新增 `occupancies: [EntityPlacement]`（默认空）；`stepOneTick()` 在 tick 递增后调用 `MovementSystem.advanceOneTick`。map 为 nil 时移动系统直接返回——**Phase 1 的 20 项测试行为完全不变**。
- `PlayerEconomy`：新增 `playerID` 字段，作为确定性序列化的稳定键载体。

## 4. 确定性设计（本阶段最关键的技术点）

### 4.1 固定步长与帧率无关
移动只在 `stepOneTick()` 内推进，速度按"格/tick"配置。`advance(elapsedSeconds:)` 用累积器把真实时间映射为整数 tick。**渲染帧率只影响 elapased 的切分方式，不影响模拟结果**——已由 `MovementTests.testFrameRateIndependence` 和 `Phase2DeterminismTests.testDifferentFrameRateSameResult`（60fps vs 30fps 状态指纹一致）验证。

### 4.2 发现并修复的真实缺陷：整数键字典序列化不确定
- **现象**：`GameState` 的 `movements`/`economies` 用字典存储。Swift `JSONEncoder` 对 `[UInt64: V]` 编码为**键值交替数组**，顺序取决于哈希顺序，导致"状态相同但序列化字节不同"。
- **排查**：写临时诊断测试定位到差异在 `movements` 数组首元素的键顺序（R-19）。
- **修复**：`GameState` 手写 `Codable`，编码时把字典按**值自带 ID 升序**转为有序数组（键嵌入 `MovementState.entityID` / `PlayerEconomy.playerID`），解码时重建字典。运行时仍用字典（便于按 ID 查询），序列化字节完全确定。
- **验证**：`Phase2DeterminismTests` 6 项 + `testCodableRoundTrip`（往返无损）全部通过。
- 测试辅助 `DeterministicFingerprint.swift` 提供规范化 JSON 指纹（递归排序所有字符串键）。

### 4.3 资源修改顺序确定
EconomySystem 为纯函数式、原子操作；经济状态按键排序编码。相同初始状态 + 相同操作顺序 → 相同指纹，已测试。

## 5. 数据与代码分离

- 地形、地图布局来自 `Data/maps/test_map_01.json`（自制地图，无版权问题）；单位/建筑占地由 `Footprint` 配置，不硬编码进模拟器。
- `MapLoader` 支持完整 `cells` 数组与稀疏 `overrides`，对尺寸、地形值、坐标越界、数量不匹配给出明确 `DataError`。

## 6. 性能数据（Windows Swift 6.4.3 Debug 实测）

| 场景 | 耗时 |
|---|---|
| 128x128 地图，100×(setTerrain+reset) | 0.0001s |
| 200 占位上 500 次碰撞查询 | ~0.21s |
| 60x60 地图对角 BFS 寻路 | ~0.003s |
| 100 单位 × 200 tick 模拟 | ~0.12s |

- `reset()` 只复原 cells 值，不重建地图结构——满足"不在每 tick 无条件重建地图"。
- 碰撞查询目前为 O(占位数×格数) 线性扫描，`SpatialSystem.collides` 每次构建 `Set`。0.21s/500 次在可接受量级，但大量实体时是可优化点（R-20），本阶段按"先正确后优化"不引入空间哈希。

## 7. 阶段边界遵守情况
- ✅ 未写第二套 Python 引擎；唯一核心仍是 Swift SharedCore。
- ✅ 未实现战斗/伤害/护甲、科技树、AI、战争迷雾、触发器。
- ✅ 未导入任何原版素材；仅自制测试地图。
- ✅ 未在 Windows 生成 IPA，未引入第三方 Apple 构建工具。
- ✅ Xcode 工程骨架保持 Phase 1 状态（本阶段未改动平台层）。
- ✅ 未进入 Phase 3。

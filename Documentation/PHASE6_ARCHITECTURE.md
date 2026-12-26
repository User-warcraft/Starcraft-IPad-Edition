# PHASE6_ARCHITECTURE.md — Phase 6 架构说明（战役与自定义地图）

> 版本：v1.0（2026-12-25）
> 适用范围：说明书第十四章 Phase 6「战役与自定义地图」+ R-23 战争迷雾可见格补齐
> 实测：Windows Swift 6.4.3，`Tools/build.ps1` BUILD_EXIT=0，`Tools/test.ps1` **151 tests, 0 failures**

## 1. 设计目标与边界

- 唯一正式核心仍是 Swift `SharedCore`；Phase 6 全部逻辑位于核心内，平台层只消费状态。
- 保持确定性：无系统时间、无随机源、无字典顺序依赖；所有集合按稳定 ID 或 (x, y) 升序编码。
- 旧阶段兼容：战争迷雾默认关闭（`GameState.fogEnabled = false`），触发器/场景默认为 nil，Phase 1–5 行为与测试不变。
- 不宣称完整 Brood War 战役编辑器；本阶段交付的是可加载、可运行、可存档的自制测试战役框架。

## 2. 模块结构

| 模块 | 文件 | 职责 |
|---|---|---|
| 地图元数据 | `World/MapMetadata.swift`、`World/MapLoader.swift` | 解析出生点 `spawns`、资源锚点 `minerals/gases`、描述；校验越界/重复 playerID/非法种族 |
| 战争迷雾 | `Abilities/FogOfWarSystem.swift`、`State/Phase6State.swift` | 每玩家可见格/已探索格；曼哈顿半径 + 高地视野加成；与 `VisibilitySystem` 隐形/探测组合判定实体可见性 |
| 触发器 | `Campaign/ScenarioSystem.swift`、`Campaign/CampaignCoding.swift` | 6 类事件、7 类条件、9 类动作；一次性/周期；扁平 `type` 字段 JSON 编码；执行顺序确定 |
| 任务目标 | `Campaign/ObjectiveSystem.swift` | 6 类目标（清场/摧毁指定类型/存活/资源/控制区域/拥有单位）；必选目标全完成 → 胜利，失败 → 失败 |
| 战役框架 | `Campaign/CampaignLoader.swift`、`Campaign/CampaignRunner.swift` | 3 关自制测试战役加载与引用校验；关卡启动、初始工人自动采集、AI 启用、关卡切换 |
| 存档 | `Campaign/SaveSystem.swift` | 版本化 `SaveFile`（完整 `GameState` + 战役索引）；`.sortedKeys` 确定性 JSON；原子写入与版本校验 |
| 门面 | `Simulation/CampaignFacade.swift`、`Simulation/Simulation.swift` | `attachScenario`、可见性查询、stepOneTick 固定顺序接入迷雾与场景 |

## 3. 固定 tick 顺序（Phase 6 扩展后）

```
state.tick += 1
  → AI 决策
  → 冷却 → 生产/建造/研究 → 隐形/探测 → 运输 → 移动 → 采集 → 战斗 → 技能/状态
  → 战争迷雾重算（每玩家可见格 ∪ 已探索格）
  → 场景系统：记录本 tick 实体移除 → 触发器（事件 → 条件 → 动作）→ 任务目标评估 → 胜负结算
```

死亡检测以「tick 开始存在的实体在本 tick 结束已不存在」为准，由 `CombatSystem.cleanupDeadEntities` 统一移除，保证 `unitDestroyed` 事件与 `destroyedCounts` 与实际战斗一致。

## 4. 确定性编码

`GameState` 手写 Codable 新增三个有序字段：
- `fogEnabled: Bool`
- `visionStates: [PlayerID: PlayerVisionState]` → 以数组按 `playerID` 升序编码，格坐标按 (x, y) 升序
- `scenarioState: ScenarioState?` → 内部 `flags` 按 key、`triggerStates` 按 triggerID、`objectives` 按 id、`destroyedCounts` 按 (playerID, typeKey) 升序

静态关卡定义 `ScenarioDefinition` 由 `Simulation.scenarioDefinition` 持有（类似 `ContentCatalog`），不进入状态编码；从存档恢复时由 `campaignID + levelIndex` 重新绑定。

## 5. 自制测试战役与地图

- `Data/campaigns/test_campaign.json`：3 关
  - `mission_01`：采集 400 矿 + 存活 90 tick；验证开局触发、增援生成、资源条件、周期消息、迷雾。
  - `mission_02`：中路区域触发增援 + 高地揭示 + 控制区域 + 摧毁敌方前哨；验证 `unitEnteredRegion`、`unitDestroyed`、`revealRegion`、`controlRegion`、`destroyAllOf`。
  - `mission_03`：对抗 easy AI 存活 240 tick；验证战役与 Phase 5 AI 集成、存档/恢复。
- `Data/maps/test_map_06_mission01.json`、`test_map_06_mission02.json`：自制地图，含出生点/矿点元数据、水面、高地与坡道；无版权素材。

## 6. 已知边界（留待后续阶段）

- 战争迷雾仅实现「可见格/已探索格 + 隐形探测组合」，未实现高低地视线阻挡与战争迷雾渲染（属 Phase 7）。
- AI 决策仍使用全知信息（未接入 `FogOfWarSystem` 信息遮蔽），避免影响 Phase 5 已验收行为；记为 R-26。
- 触发器动作不含「任务失败倒计时」「单位变身/合并」「对话分支」，按说明书阶段边界留待 Phase 7/8。

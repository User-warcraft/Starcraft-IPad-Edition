# Phase 5 完成报告（AI 系统）

> 日期：2026-12-25
> 范围：说明书第十四章 Phase 5「实现多个难度等级的电脑玩家」
> 结论：**通过 Windows 实测验收**——`Tools/build.ps1` BUILD_EXIT=0，`Tools/test.ps1` **134 tests, 0 failures**（旧基线 118 + Phase 5 新增 16）。

## 1. 说明书验收条件对照

| 说明书要求 | 实现与测试证据 |
|---|---|
| 多个难度等级 | `AIDifficulty`（easy/medium/hard）与 `AIParameters` 九项策略参数；`testDifficultyParametersAndRegistration`、`testDifficultyHierarchyInSameScenario` |
| 独立采集资源 | 闲置工人自动分配矿点/气矿、资源耗尽沿用 Phase 4 自动改采；`testAIGathersResourcesIndependently` |
| 建造 | 三族 `AIBuildPlan` 建造顺序 + 确定性螺旋选址 + 补给缺口自动补建；`testAIConstructsBuildingsInOrder`、`testAIRespectsSupplyAndExpandsSupplyCap`、`testBuildPlanForAllRaces` |
| 生产 | 按建筑与人口训练工人及三族战斗单位；`testAITrainsWorkersAndCombatUnits`、`testAllThreeRacesAIFullLoop`（三族） |
| 扩张 | 中/高难度在主力建筑建成后于远处矿点开设分基地；`testAIExpandsToDistantMineralNode`（含 easy 不扩张对照） |
| 进攻 | 兵力达阈值后集中推进并造成实际伤害；`testAILaunchesAttackWithSufficientArmy`、`testAIvsAIHardMatch` |
| 防守 | 敌人接近基地时切 `.defense` 姿态并回防；`testAIDefendsBaseWhenEnemyApproaches` |
| 研究与三族适配 | 中/高难度按优先级研究升级；`testAIResearchesUpgradesOnMediumAndHard` |
| 确定性与存档 | `GameState.aiStates` 有序 Codable、两次独立运行与 reset 重跑指纹一致；`testAIStateCodableRoundTripAndFingerprint`、`testAIDeterminismAcrossIdenticalRuns`、`testAICombatDeterminismAndReset` |

## 2. 真实执行结果

- 构建：`Documentation/BuildReports/build_phase5.log`（BUILD_EXIT=0）
- 测试：`Documentation/BuildReports/test_phase5_final.log`（TEST_EXIT=0，**134 tests, 0 failures**，192.2s）
- 说明：Windows 残留测试进程仍占用主目录 `SharedCoreTests.dll`，`Tools/test.ps1` 自动回退到隔离 scratch 目录完成验证（R-22）。

## 3. 本轮修复的关键问题

1. `ProductionSystem.issueBuild` 预分配 ID 未推进 `nextEntityID`：同一 tick 多建造会覆盖进度键，导致 AI 反复下发扩张却无法建成；已修复。
2. AI 每决策 tick 重发移动指令导致低速单位（<1 格/决策间隔）进度清零原地踏步；改为 `commandEngage` 仅在命令变化时重发。
3. `Simulation.reset()` 不捕获初始化后追加的实体/AI 配置；新增 `captureInitialState()`，`enableAI`/`disableAI` 同步初始快照。
4. 建造优先级调整为 补给 > 扩张 > 主建造顺序，且扩张需先有建成生产力建筑，避免开局施工槽被长时扩张占满。

## 4. 本轮新增/修改文件

**新增源码**：`AI/AIDifficulty.swift`、`AI/AIBuildPlan.swift`、`AI/AIController.swift`、`Simulation/AIFacade.swift`

**修改源码**：`Simulation/Simulation.swift`、`Production/ProductionSystem.swift`、`State/GameState.swift`

**新增测试**：`Phase5TestSupport.swift`、`Phase5MechanismTests.swift`（12 项）、`Phase5ComprehensiveTests.swift`（4 项）

**文档/日志**：`PHASE5_ARCHITECTURE.md`、本报告、`DEVELOPMENT_ROADMAP.md` v0.9、`RISK_REGISTER.md` v0.6、`BuildReports/build_phase5.log`、`test_phase5_final.log`

## 5. 残余限制与下一步决策建议（待用户拍板）

- 残余缺口见 R-23（战争迷雾可见格、单位合并/建筑变异等）与 R-24（AI 平衡未做胜率标定）。
- 按说明书顺序，下一阶段为 **Phase 6：战役与自定义地图**（地图系统、触发器、任务目标、战役框架、存档）。
- **推荐**：先补 **战争迷雾可见格表 + R-20 空间哈希**，再进入 Phase 6——触发器与任务目标都依赖"单位可见/进入区域"判定，且能为 AI 提供真实信息遮蔽。
- **备选 A**：直接启动 Phase 6，用简化可见性（当前探测判定）先打通自制测试战役与存档闭环。
- **备选 B**：提前启动 iPad 最小 SpriteKit 渲染闭环 + 借 Mac 验证 R-17，尽早打通端到端画面。

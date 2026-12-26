# Phase 5 架构说明 — AI 系统

> 文档版本：v1.0（2026-12-25）
> 依据：说明书第十四章「Phase 5：AI 系统」——实现多个难度等级的电脑玩家；验收条件为独立采集资源、建造、生产、扩张、进攻和防守。
> 唯一核心：Swift SharedCore（Windows 实测 134/134 通过）；Python 不参与模拟。

## 1. 新增模块与改动

| 模块 | 文件 | 职责 |
|---|---|---|
| AI | `AI/AIDifficulty.swift` | `AIDifficulty`（easy/medium/hard）、`AIParameters`、`AIPosture`、`AIStats`、`AIPlayerState` |
| AI | `AI/AIBuildPlan.swift` | 三族建造规划键位表（建造顺序、战斗单位优先级、升级优先级、补给/交货/精炼/防御建筑键）与种族推断 |
| AI | `AI/AIController.swift` | 确定性决策主循环：采集、防守、补给、扩张、建造、生产、研究、进攻；螺旋选址与接近点计算 |
| Simulation | `Simulation/AIFacade.swift` | `enableAI` / `disableAI` / `aiState(for:)`，同步写入初始快照以保持 reset 配置 |
| Simulation | `Simulation/Simulation.swift` | tick 顺序开头调用 `AIController.advanceOneTick(in:)`；新增 `captureInitialState()` |
| Production | `Production/ProductionSystem.swift` | `issueBuild` 预分配 ID 立即推进 `nextEntityID`，避免同 tick 多次建造互相覆盖进度键 |
| State | `State/GameState.swift` | `aiStates` 按 playerID 有序编码，保证状态指纹与存档确定性 |

## 2. 固定 tick 顺序（Phase 5）

```
tick → AI 决策 → 冷却 → 生产/建造/研究 → 可见性/探测 → 运输 → 移动(A*) → 采集 → 战斗 → 技能/状态
```

AI 只通过 `Simulation` 命令门面（`issueGather` / `issueBuild` / `issueTrain` / `issueResearch` / `issueAttack` / `issueMove`）下发指令，与人类玩家共享全部资源、人口、前置、占格、可见性校验；不使用随机源、系统时钟或资源作弊。

## 3. 难度梯度（策略参数，不含单位数值）

| 参数 | easy | medium | hard |
|---|---:|---:|---:|
| 决策间隔（tick） | 60 | 25 | 10 |
| 每交货建筑工人上限 | 6 | 9 | 12 |
| 最大交货建筑数 | 1 | 2 | 3 |
| 进攻兵力阈值 | 10 | 6 | 4 |
| 防守警戒半径（格） | 6 | 8 | 10 |
| 最大并行施工 | 1 | 1 | 2 |
| 建造/研究矿物缓冲 | 100 | 60 | 40 |
| 扩张 / 升级 / 防御建筑 | 关 | 开 | 开 |

## 4. 决策流程与确定性约束

1. **采集**：闲置工人按最近节点（曼哈顿距离、nodeID 平局）分配；有精炼建筑时按约 1:3 比例分配采气工人。
2. **防守**：敌人进入任一己方建筑 `defenseRadius` 内且可被探测时，姿态切为 `.defense`，战斗单位锁定最近威胁并移动到接近点。
3. **建造优先级**：每个决策 tick 最多下发一条建造指令，顺序为 补给缺口 → 扩张（需已有建成生产力建筑）→ 建造顺序；螺旋选址按 `(半径, dx, dy)` 遍历并排除地形障碍、资源节点与已有建筑占格。
4. **生产**：交货建筑补工人，生产建筑按三族单位优先级训练部队（校验前置/成本/人口）。
5. **研究**：中/高难度按升级优先级研究，要求对应建筑已建成且满足前置。
6. **进攻**：无本土威胁且战斗单位达到阈值时，锁定距基地最近的可见敌方实体，姿态切为 `.attack` 并递增 `attackWaveID`；仅在命令变化时重发移动/攻击指令，避免高频重置移动进度。
7. **持久化**：`AIPlayerState`（含 `AIStats` 七项计数）随 `GameState` 有序编码；`reset()` 保留 AI 注册但清空统计与进度。

## 5. 已知边界（留待 Phase 6+）

- 无战争迷雾可见格表，AI 的目标可见性使用 Phase 4 的探测/隐形可见性判定，不模拟"未探索区域"信息遮蔽。
- 无分兵多线操作、空投突袭与战术技能自动施放；进攻为单波次集中推进。
- 难度平衡仅以命令吞吐与阈值梯度验证，尚未在真实对局中做胜率标定（见 R-24）。

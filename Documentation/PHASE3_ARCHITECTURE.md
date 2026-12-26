# PHASE3_ARCHITECTURE.md — Phase 3 架构（Terran 垂直切片）

> 版本：v1.0　日期：2026-12-25
> 范围：按用户 2026-12-25 拍板「直接进 Phase 3（先做 Terran 单族垂直切片）」执行。
> 唯一核心仍为 Swift SharedCore；沿用 Phase 1/2 的确定性、固定步长与数据代码分离约定。

## 1. 模块分层

```
SharedCore/Sources/SharedCore/
├── Content/     ContentTypes.swift, ContentLoader.swift, ContentBootstrap.swift   [新增]
├── Combat/      Damage.swift, CombatSystem.swift                                 [新增]
├── Economy/     MiningSystem.swift                                               [新增]
├── Production/  ProductionSystem.swift                                           [新增]
├── Abilities/   AbilitySystem.swift                                              [新增]
├── State/       Phase3State.swift                                                [新增]
│                GameState.swift（扩展字段 + 有序 Codable + 辅助方法）            [修改]
└── Simulation/  Simulation.swift（catalog、命令门面、固定 tick 顺序）            [修改]
Data/content/    terran.json, README.md                                            [新增]
```

## 2. 数据驱动

- `ContentCatalog` 持有 `units / upgrades / abilities` 三个只读字典，由 `ContentLoader` 从 JSON 加载并校验：
  - key 唯一性、数值非负、武器合法性、footprint 合法性；
  - 引用完整性（producedAt / requires / abilities / building / requiredTech）。
- `Entity.typeKey` 作为外键；`ContentBootstrap.registerEntity` 负责创建 `EntityVitals`、工人状态、占用/提供人口，并在建筑完成时登记 `completedTechs` 作为前置解锁。
- 升级加成由 `ContentBootstrap` 按单位类别查询（步兵 / 机械地面 / 空军三条升级线），U-238 Shells 增加 Marine 射程 1。

## 3. 固定步长执行顺序（Simulation.stepOneTick）

```
tick += 1
 CombatSystem.tickCooldowns
 ProductionSystem.advanceOneTick   (研究 → 生产/建造)
 MovementSystem.advanceOneTick
 MiningSystem.advanceOneTick
 CombatSystem.advanceOneTick       (攻击/溅射 → 死亡清理)
 AbilitySystem.advanceOneTick      (能量回复/状态计时/Irradiate → 死亡清理)
```

`catalog == nil` 时仅执行 `MovementSystem.advanceOneTick`，保持 Phase 1/2 路径行为与全部旧测试不变。

## 4. 确定性策略

- 所有新增 GameState 字段均通过**自带稳定 ID 的有序数组**编码（沿用 R-19 修复方案），不依赖 Swift 整数键字典的编码顺序：
  `vitals`、`workerStates`、`productionStates`、`researchStates`、`techStates`、`combatOrders`、`resourceNodes`。
- 所有系统按实体/玩家 ID 升序遍历，无时钟、无随机数、无闭包捕获外部可变状态。
- 生命/护盾/能量/矩阵以 `Double` 存储：0.5 半点伤害与 0.035/tick 能量回复可二进制精确或同平台稳定表示。

## 5. 已核实机制实现要点

- 伤害顺序（GAME_COMPATIBILITY.md 4.2）：Defensive Matrix → 护盾（100% 无视体型，减护盾护甲）→ HP（先减基础护甲，再乘体型倍率）→ 最低 0.5。
- 采集：工人 → 资源节点 → 采集 8 单位 → 返回 Command Center 交货；气体需 Refinery 存在；节点耗尽自动停止。
- 建造/生产/研究：EconomySystem 原子扣费、前置校验、占格校验、人口与供给上限校验；死亡释放人口。
- 技能真实效果：Stim（扣 HP + 射速翻倍）、EMP（清零护盾/能量/矩阵）、Lockdown（机械单位禁用）、Defensive Matrix（250 吸收）、Yamato（260 Explosive）、Irradiate（持续伤害）、Siege Mode（切换坦克模式）。

## 6. 阶段边界与未解决项

- 仅 Terran；Zerg / Protoss 数据待下一批次（D4 Protoss 清单仍未核实）。
- Spider Mine / Nuclear Missile / 运输 / 建筑起飞降落 / 高低地 / 迷雾 / 隐形留待 Phase 4。
- 空间查询仍为线性扫描（R-20），A* 与空间哈希留待后续优化批次。
- 近似值清单见 `PHASE3_DATA_SOURCES.md` 第 2 节。

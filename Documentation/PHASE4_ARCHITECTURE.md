# Phase 4 架构说明 — 完整战斗与地图机制

> 文档版本：v1.0（2026-12-25）
> 依据：说明书第十四章「Phase 4：完整战斗和地图机制」
> 唯一核心：Swift SharedCore（Windows 实测 118/118 通过）；Python 不参与模拟。

## 1. 新增模块与改动

| 模块 | 文件 | 职责 |
|---|---|---|
| World | `MapRules.swift` | 数据驱动地图特殊规则：高地视野/射程/伤害、近战高度差限制、悬崖与坡道、菌毯加速、溅射友伤、探测半径加成 |
| World | `MapLoader.swift` | 解析地图 JSON `rules` 字段（坡道/菌毯坐标越界校验） |
| Pathfinding | `AStarPathfinder.swift` | 确定性 A*（8 邻域、禁止切角、地形代价、动态障碍、逐边通行）；最小堆按 `(f, h, index)` 稳定排序 |
| Abilities | `VisibilitySystem.swift` | 隐形/永久隐形/潜地可见性、探测半径、离开探测后 15 tick 残留 |
| Movement | `TransportSystem.swift` | 装载/立即卸载/飞往空投点后自动卸载/运输机被击毁释放乘客 |
| State | `Phase4State.swift` | `TransportPassenger`、`TransportState`、`TransportResult`、`MiningEvent` |
| State | `GameState.swift` / `Phase3State.swift` | `mapRules`、`transports` 有序编码；`cloaked`、`detectedTicks` |
| Combat | `CombatSystem.swift` / `Damage.swift` | 高地射程加成与近战限制、溅射距离衰减（100%/50%/25%）、可选友伤、伤害倍率因子、目标可见性校验 |
| Economy | `MiningSystem.swift` | 资源耗尽事件与工人自动改采邻近剩余矿点；寻路失败原子回滚 |
| Simulation | `Simulation.swift` | tick 顺序插入可见性/运输；新增 `issueMove`、`issueLoad`、`issueUnload` 门面 |

## 2. 固定 tick 顺序（Phase 4）

```
tick → 冷却 → 生产/建造/研究 → 可见性/探测 → 运输 → 移动(A*) → 采集 → 战斗 → 技能/状态
```

状态全部值类型，`GameState` 自定义 `Codable` 将字典按值 ID 升序编码为数组，保证字节级确定性。

## 3. 规则口径与近似说明

- **高低地**：高地视野 +1、远程对低地射程 +1、近战不能跨高度差攻击；地面单位不可直跨悬崖，必须走 `rules.ramps` 坡道；`highGroundDamageBonus` 默认 0（忠实原版无高地伤害加成），可由自定义地图开启。
- **隐形与探测**：Ghost（能量消耗约 1.25/秒）、Wraith（需 `terran_cloaking_field`）、Arbiter 区域隐形、Dark Templar 永久隐形；Burrow 潜地；探测单位按视野+`detectionRangeBonus` 判定，离开后 15 tick 残留；EMP 冲击波显形隐形与潜地单位。
- **运输**：Dropship / Shuttle / Overlord 数据已带 `cargoSlots=8`；装载半径 2 格、每乘客 1 格；空军可越过水面与建筑占格直飞空投；运输机被击毁时乘客在周边可通行格迫降（无落点则阵亡）。
- **特殊伤害**：Explosive / Concussive / Normal 体型矩阵 + 护盾/护甲/Defensive Matrix 顺序；溅射按中心 100%、距离 1 为 50%、距离 2 为 25% 衰减；`splashFriendlyFire` 默认 false 以保持 Phase 3 兼容。
- **资源耗尽**：节点 `remaining` 归零后触发 `.nodeDepleted`，工人优先自动改采最近同类型剩余矿点；全部耗尽后转 idle，`issueGather` 明确返回 `.nodeExhausted`。
- **菌毯**：仅 Zerg 地面单位在 `rules.creepCells` 上获得 `creepSpeedMultiplier`（默认 1.25）。

## 4. 数据文件

- `Data/maps/test_map_04.json`：20×16 测试地图，含高地台地、双坡道、水域、菌毯区与完整 `rules` 配置。
- `Data/content/terran.json`：新增 2 项隐形技能（Ghost Cloak / Wraith Cloaking Field），技能数 7→9。
- `Data/content/protoss.json`：Dark Templar `permanentCloak: true`，Arbiter 新增区域隐形，技能数 8→9。
- 三族合计：91 单位/建筑、79 升级/科技、25 技能。

## 5. 已知边界（留待 Phase 5+）

- 战争迷雾（每玩家可见格集合与渲染层）尚未实现；当前仅实现单位可见性/探测判定。
- 单位合并（Archon / Dark Archon）、建筑变异（Lurker / Sunken / Spore）、虫毯动态生长与 Pylon 供能场未实现。
- 空中单位对地/对空占位与碰撞仍按 1×1 简化；空间占格仍线性扫描（R-20）。

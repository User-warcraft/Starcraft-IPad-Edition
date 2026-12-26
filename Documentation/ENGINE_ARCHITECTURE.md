# ENGINE_ARCHITECTURE.md — 引擎架构设计

> ⚠️ **历史文档 · 已被取代（2026-12-26 独立验收整改时标注）**
> 本文档是 Phase 0 时期的架构**蓝图**，其中的"Swift + Python 双引擎""Windows 用 Python 模拟器""iPad 用 Swift Playgrounds (.swiftpm)"方案**均已废弃，从未实现**。
> 现行唯一正式架构见 `GAME_CORE_DECISION.md` 与 `DEVELOPMENT_ROADMAP.md`：
> - **唯一正式游戏核心：Swift SharedCore**（SwiftPM 包，Foundation-only，Windows/macOS/Linux 同源编译）
> - Python 仅用于离线工具与校验脚本（如 `Tools/verify_structure.py`），**不存在第二套模拟引擎**
> - iPad 端为标准 **Xcode 工程**（`Platforms/iPadApp/StarCraftPad.xcodeproj`），非 Swift Playgrounds
> 本文档保留仅为记录设计决策历史，第 3/4/5/6/7 节的原则（固定步长、确定性、ECS、子系统契约）仍适用于现行实现。

> 文档版本：v0.1（Phase 0，架构设计稿）
> 生成日期：2026-12-13
> 状态：**设计完成，尚未实现**；本文是蓝图，不代表任何代码已存在
> 依据：说明书 2.4 双端架构、第四章核心机制、第十一章同步、第十三章性能

## 1. 架构总原则

1. **模拟与渲染彻底分离**：SharedCore 只做确定性状态推进，绝不调用任何渲染 API；渲染层只读状态、不写状态。这条对应说明书 2.4 "不得破坏 SharedCore 与平台渲染层的分离"与 13 "模拟逻辑与渲染分离"。
2. **数据驱动**：所有单位/建筑/武器/科技/升级属性来自集中数据表（说明书 3 "属性必须集中存储，不能硬编码在渲染代码中"）。
3. **固定步长模拟**：逻辑以固定 tick 推进（建议 1/30 秒，即 33.3ms），渲染可独立帧率。这是说明书 11 deterministic lockstep 与 13 固定步长的基础。
4. **确定性**：同一初始状态 + 同一输入序列 → 同一结果。为存档、回放、多人同步、测试复现服务。随机数必须是可播种的伪随机，禁止用系统随机。
5. **可测试**：每个子系统有明确输入/输出契约与测试向量。

## 2. 目录结构（基于说明书 2.4，按路线 A 调整）

```
StarCraft-iPad-Edition/
├── Data/                      # 唯一数据源（Data-Driven 核心）
│   ├── units.json             # 单位定义（属性表）
│   ├── buildings.json         # 建筑定义
│   ├── weapons.json           # 武器/伤害类型/射程/间隔
│   ├── upgrades.json          # 升级与影响
│   ├── technologies.json      # 科技与解锁
│   ├── abilities.json         # 技能与状态效果
│   └── test_vectors/          # 跨平台一致性测试向量
├── SharedCore/               # 纯逻辑，平台无关
│   ├── Simulation/            # 固定步长循环、时间、命令队列
│   ├── ECS/                   # 实体-组件存储（见第 4 节）
│   ├── Combat/                # 伤害计算、目标选择、弹道
│   ├── Economy/               # 采集、交付、成本、人口
│   ├── Pathfinding/           # A*、流场、碰撞、避让
│   ├── Terrain/               # 网格、高度、可通行性
│   ├── FogOfWar/              # 可见性、视野、隐形
│   ├── AI/                    # 经济/建造/军事/难度决策
│   ├── Technology/            # 科技树、升级应用
│   ├── Triggers/              # 触发器解释器
│   ├── MapSystem/             # CHK 解析、地图模型
│   ├── SaveSystem/            # 状态序列化、版本迁移
│   └── RNG/                   # 可播种确定性随机
├── Platforms/
│   ├── iPadApp/               # Swift Playgrounds (.swiftpm)
│   │   ├── SwiftUI/           # 菜单、设置、HUD
│   │   ├── SpriteKit/         # 2D 渲染
│   │   ├── TouchControls/     # 触控（见 IPAD_CONTROLS.md）
│   │   └── Bridge/            # Swift 版 SharedCore 适配
│   └── WindowsTest/           # Python 3.13
│       ├── simulator.py       # Python 版 SharedCore
│       └── debug_tools/       # 日志、回放、数据校验
├── Tests/
│   ├── UnitTests/ CombatTests/ EconomyTests/
│   ├── PathfindingTests/ AITests/ IntegrationTests/
│   └── CrossPlatform/         # 用 test_vectors 校验两端一致
├── Tools/                     # 数据转换、地图工具、校验脚本
└── Documentation/             # 本 Phase 0 八份文档
```

> 路线 A 下，SharedCore 的"实现"在两端各有一份（Swift / Python），但**数据与测试向量共享**。这是 D1 决策的落地形态。

## 3. 模拟主循环（固定步长）

```
while running:
    dt = clamp(real_elapsed, 0, MAX_FRAME_TIME)
    accumulator += dt
    while accumulator >= TICK:          # TICK = 1/30 s（待性能实测调整）
        process_input_queue(tick)        # 有序消费玩家/AI 命令
        simulation_step(tick)            # 纯逻辑推进
        accumulator -= TICK
    render(interpolate(previous_state, current_state))  # 渲染层只读
```

- 输入以 `(tick, playerId, command)` 入队，保证可重放。
- `simulation_step` 内各子系统顺序固定：命令 → 经济/生产 → 移动/寻路 → 战斗/技能 → 状态/触发器 → 迷雾 → 胜负判定。顺序固定是确定性前提。
- 渲染用插值避免 30Hz 逻辑在大屏上显得卡顿；插值只在渲染层做。

## 4. 世界模型与 ECS 决策

采用**轻量 ECS**（实体 ID + 组件字典），原因：RTS 单位类型多、状态组合多（隐形+潜地+被辐射+装车等，说明书 5.4 状态列表），继承体系会组合爆炸。

核心组件（草案）：
- `Transform`（格坐标 + 亚格位移）、`Movement`（速度/路径/碰撞半径）
- `Health`（HP/护盾/护甲/体型）、`Weapon`（伤害类型/射程/间隔/目标过滤）
- `Owner`（玩家/中立）、`Status`（状态集合：Cloaked/Burrowed/Stimmed/…）
- `Vision`（视野半径/探测能力）、`Production`（队列/建造进度/科技依赖）
- `Resource`（携带矿物/瓦斯）、`Cargo`（运输装载）

**已验证依据**：体型（Small/Medium/Large）与伤害类型的倍率关系是原版明确机制（见 GAME_COMPATIBILITY.md 4.2），因此 `Health` 必须含体型字段，`Weapon` 必须含伤害类型字段——这不是臆测。

## 5. 子系统接口契约（摘要）

| 子系统 | 输入 | 输出 | 关键不变量 |
|---|---|---|---|
| Combat | 攻击者/目标组件、武器定义、RNG | 伤害事件序列 | 护甲先减、体型倍率在护甲后、护盾承受全额伤害（已验证机制） |
| Pathfinding | 起点/终点、地形网格、动态障碍 | 路径点序列 | 不可达必须返回明确失败，不得直线穿越 |
| Economy | 工人状态、资源节点、建筑 | 采集/交付事件 | 真实采集流程，非定时器加钱（说明书 4.1） |
| FogOfWar | 所有视野源、隐形/探测 | 每玩家可见性图 | 不得泄露未发现敌方信息（说明书 6.4） |
| Triggers | 条件/动作、世界状态 | 世界变更 | 独立解释器，不散落地图代码（说明书 8.3） |
| SaveSystem | 完整模拟状态 + 版本号 | 存档字节 | 含生产/科技/状态/触发器，不只存单位位置（说明书 12） |

## 6. 确定性与多人预留

- 说明书 11 建议研究 deterministic lockstep。架构预留：固定步长 ✅、确定性 RNG ✅、输入队列 ✅、状态校验（哈希）接口 ✅。
- **多人同步本体不在 Phase 0~7 的交付范围**；本架构只保证"未来可实现"，不代表已实现。不得对外宣称支持联网（说明书 11）。

## 7. 性能策略（对齐说明书第十三章）

- 对象池：弹道、粒子、路径节点复用，减少 GC。
- 寻路预算：每 tick 限制 A* 展开节点数，分批分摊；大规模移动用流场（flow field）缓存。
- 迷雾更新：按视野变化增量更新，而非全图重算。
- 行为更新：单位 AI 分帧调度，避免每帧全量决策。
- 压力场景内建：50/100/200/500 单位测试开关，记录平均/最低 FPS、模拟耗时、寻路耗时（说明书 13）。

## 8. 明确未解决 / 待研究

- `TICK` 频率（30Hz/60Hz）需在 iPad 真机性能实测后定；此处仅为建议。
- ECS 具体组件划分需在第一版数据表落地后复核。
- Swift 版与 Python 版模拟的确定性对齐方法需在 Phase 1 通过测试向量验证。

## 9. 相关文档

- TECHNICAL_FEASIBILITY.md（D1 路线选择）
- GAME_COMPATIBILITY.md（机制数据依据）
- DEVELOPMENT_ROADMAP.md（分阶段落地）

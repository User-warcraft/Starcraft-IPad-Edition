# PHASE1_ARCHITECTURE.md — Phase 1 工程架构说明

> 版本 v1.0，2026-12-13
> 状态：Phase 1 工程基础已建立并在 Windows 实测通过

## 1. 唯一核心与平台边界

```
                  ┌─────────────────────────────────────┐
                  │        SharedCore (Swift, 唯一核心)     │
                  │  Configuration / State / Simulation / Data │
                  │  零 Apple UI/渲染框架依赖                  │
                  └─────────────────────────────────────┘
                       ▲ 同一份源码                    ▲
        Windows 编译+XCTest                      Mac/Xcode 编入 App
        (build.ps1/test.ps1)                     (本地 SwiftPM 包引用)
                       │                              │
                  ┌────┴────┐                  ┌────────┴────────┐
                  │ Tools/  │                  │ Platforms/iPadApp│
                  │ 自动化脚本│                  │ SwiftUI 占位界面   │
                  └─────────┘                  │ 渲染协议接口(未实现)│
                                               └─────────────────┘
```

- **SharedCore** 是唯一正式游戏核心，平台无关，只产出/推进状态。
- **Platforms/iPadApp** 只做渲染与输入（Phase 1 仅占位界面 + 接口），不写游戏逻辑。
- Foundation 用于 JSON IO，是 Swift 跨平台基础库，非 Apple 专有框架。

## 2. SharedCore 模块

| 模块 | 文件 | 职责 | Phase 1 范围 |
|---|---|---|---|
| Configuration | GameConfiguration.swift | 固定步长配置 + 校验 | tickHz/地图尺寸，validate() |
| Player | Player.swift | 玩家/中立阵营身份 | id/name/isNeutral |
| Entity | Entity.swift | 实体最小结构 | id/typeKey/owner/格坐标；不硬编码单位属性 |
| GameState | GameState.swift | 完整状态 + ID 分配 | tick/players/entities/nextEntityID；addEntity 确定性分配 |
| Simulation | Simulation.swift | 固定步长框架 | stepOneTick / advance(ticks) / advance(elapsed) / pause / resume / reset |
| Data | DataLoader.swift | JSON 加载/校验/错误报告 | loadConfiguration / loadPlayers；DataError 分类 |

### 固定步长设计（Simulation）
- tick 时长 = `1 / tickHz`（配置驱动）。
- 唯一推进入口 `stepOneTick()`，无系统时间/随机参与 → 确定性。
- `advance(elapsedSeconds:)` 用累积器把真实时间映射为整数 tick；用相对 epsilon 消除 `1/10` 等浮点边界漂移（实测发现并修复）。
- 暂停时所有推进入口返回 0；`reset()` 恢复初始快照（状态、tick、累积器、暂停态）。

## 3. 数据系统
- 数据与代码分离：配置在 `Data/game_config.json`、`Data/players.json`。
- `DataLoader` 解码为 DTO → 校验 → 领域对象；错误统一为 `DataError`（fileNotFound / readFailed / decodeFailed / validationFailed）。
- Phase 2+ 扩展 units/buildings/weapons，通过 Entity.typeKey 外键关联。

## 4. Xcode 工程骨架（Mac 就绪）
- `Platforms/iPadApp/StarCraftPad.xcodeproj/project.pbxproj`：标准 Xcode 14+ 格式，objectVersion 56。
- 通过 `XCLocalSwiftPackageReference "../../../SharedCore"` 本地引用核心（相对工程目录）。
- `Info.plist`：仅横屏（LandscapeLeft/Right），iPadOS 16+，TARGETED_DEVICE_FAMILY=2。
- `Assets.xcassets` + AppIcon 占位（无原版素材）。
- `RenderAPI/RenderProtocol.swift`：渲染层接口设计，**不 import SpriteKit**，保持平台边界；Phase 2+ 由 SpriteKit 渲染器实现。
- 静态校验：花括号/圆括号配平、26 个对象 ID 全部有定义、12 个关键 section 齐全。
- 未在 Windows 构建 IPA（按约定）；未在 Mac 实机构建（后期借 Mac）。

## 5. 测试体系（Windows 实测 20 tests / 0 failures）
| 测试类 | 覆盖 |
|---|---|
| StateTests | GameState 初始化、玩家初始化、实体创建、注入实体后的 ID 唯一 |
| SimulationTests | 配置校验、显式 tick 推进、按真实时间推进、暂停/继续、重置、负/NaN 时间忽略 |
| DataLoaderTests | 配置/玩家加载成功、解码错误、校验错误、文件不存在、重复 ID、空列表 |
| DeterminismTests | 相同状态+输入→相同指纹、不同初始 tick→不同指纹、reset 恢复基线 |

确定性指纹：用 `JSONEncoder.outputFormatting = .sortedKeys` 编码 GameState 为 Data 逐字节比较。

## 6. 明确未做（Phase 1 禁止项）
- 无第二套 Python 引擎。
- 无完整单位/建筑/科技/战斗/寻路/AI。
- 无原版素材导入。
- 无 IPA 生成、无第三方 Apple 构建工具。
- 未进入 Phase 2。

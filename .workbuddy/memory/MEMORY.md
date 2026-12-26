# 项目长期约定（StarCraft: iPad Edition）

## 协作模式（2026-12-25 用户更新，现行有效）
- **策划权已由用户接管**（取代原"GPT 主导"）：用户决定阶段范围、需求与优先级；WorkBuddy（Hy4）只按指令执行，不自行决定项目方向、不擅自进入下一阶段。
- **每次任务结束的回复一律采用「简洁工作总结」形式**（2026-12-25 用户要求"以简洁方式呈现"）：要点式，保留关键结果/数据 + 新增/修改文件清单，不写长篇报告。
- **每个阶段完成后，必须主动给出「下一步决策建议」**：明确推荐做什么、为什么、备选方案与前置条件/风险，供用户拍板；**只给建议，不代替用户决策、不自动启动下一阶段**。

## 开发模式（2026-12-13 用户最终决定，优先级最高）
- **最终原则**：Windows 负责开发，Mac（如果必要）负责最终 Apple 平台构建，iPad 只负责接收成果和验收。
- Windows 完成全部日常开发、逻辑编译、自动化测试；iPad 仅用于最终验收（接收/安装/运行/检查画面操作性能兼容性）。
- 用户可在项目后期**借一台 Mac** 完成编译/签名/生成安装包；现在无需购买 Mac，也不参与日常开发。
- 不要求 Windows 本地生成 IPA；不为绕开 Mac 强行采用未验证的第三方工具。**KXBuild 可研究，但不得成为项目强制依赖**。
- 源码从第一天保持标准 Xcode 工程结构（.xcodeproj + SwiftPM + Assets.xcassets + build 脚本 + ExportOptions.plist），确保借来的 Mac 一次构建成功，避免后期重构。
- 交付链技术与就绪清单见 `Documentation/IPAD_DELIVERY_PIPELINE.md`。

## 唯一核心（2026-12-13 确定，不可擅自改变）
- **唯一正式游戏核心 = Swift SharedCore 单一实现**（见 `Documentation/GAME_CORE_DECISION.md`）。Windows 与 iPad 复用同一份 Swift 源码；**Python 不得实现第二套模拟引擎**。
- 该决策取代 Phase 0 的"路线 A 双实现(Swift+Python)"旧方案。

## 当前进度
- Phase 0（技术研究 + 8 文档）✅ 完成。
- Phase 1（核心工程基础建设）✅ 完成（2026-12-13）：Windows Swift 6.4.3 编译 + XCTest 20/20 通过；详见 `Documentation/PHASE1_COMPLETION_REPORT.md`。
- Phase 2（基础 RTS 世界系统）✅ 完成（2026-12-13）：Map/Terrain/Spatial/Economy/Movement/Pathfinding，XCTest **74/74** 通过；详见 `Documentation/PHASE2_COMPLETION_REPORT.md`、`PHASE2_ARCHITECTURE.md`。
- Phase 3（说明书口径：三大种族完整内容）✅ 完成（2026-12-25）：`Data/content/{terran,protoss,zerg}.json` 合计 91 单位/建筑、79 升级/科技、22 技能（Phase 4 增至 25 技能），全部技能真实效果与三族升级线、采集/生产/研究/状态效果、三族对战确定性；XCTest **102/102** 通过（旧基线 74 + Terran 16 + 三族 12）。R-21（Clang shim 断言）已查明为 `.build` 模块缓存损坏并关闭。详见 `Documentation/PHASE3_COMPLETION_REPORT.md`、`PHASE3_DATA_SOURCES.md`、`BuildReports/build_phase3_allraces.log`、`test_phase3_allraces.log`。
- Phase 4（说明书口径：完整战斗与地图机制）✅ 完成（2026-12-25）：`MapRules` 高低地/悬崖坡道/菌毯/溅射友伤、`AStarPathfinder` 确定性 A*、`VisibilitySystem` 隐形/探测/EMP 显形、`TransportSystem` 装载/卸载/空投/坠毁释放、资源耗尽自动改采；新增 `Data/maps/test_map_04.json`；XCTest **118/118** 通过，三族综合对战与状态指纹确定性 2/2。详见 `Documentation/PHASE4_COMPLETION_REPORT.md`、`PHASE4_ARCHITECTURE.md`、`BuildReports/build_phase4.log`、`test_phase4_final.log`。
- Phase 5（说明书口径：AI 系统）✅ 完成（2026-12-25）：easy/medium/hard 三档确定性电脑玩家，独立采集/建造/生产/扩张/进攻/防守 + 升级研究与三族适配；`GameState.aiStates` 有序 Codable；XCTest **134/134** 通过（旧 118 + Phase 5 新增 16），三族 AI 闭环、AI vs AI、难度梯度与 reset 重跑确定性通过。详见 `Documentation/PHASE5_COMPLETION_REPORT.md`、`PHASE5_ARCHITECTURE.md`、`BuildReports/build_phase5.log`、`test_phase5_final.log`。
- Phase 6（说明书口径：战役与自定义地图）✅ 完成（2026-12-25，用户授权自行决策推进）：`FogOfWarSystem` 每玩家可见格/已探索格（R-23 迷雾部分关闭）、`MapMetadata` 出生点/资源锚点、`ScenarioSystem` 6 事件/7 条件/9 动作、`ObjectiveSystem` 6 类目标、`CampaignLoader`/`CampaignRunner`、`SaveSystem` 版本化存档；`Data/campaigns/test_campaign.json` 3 关 + 2 张自制地图；XCTest **151/151** 通过（旧 134 + 新增 17），3 关端到端与存档恢复确定性通过。详见 `Documentation/PHASE6_COMPLETION_REPORT.md`、`PHASE6_ARCHITECTURE.md`、`BuildReports/build_phase6.log`、`test_phase6_final.log`。
- **Phase 7 需用户单独批准，不得擅自进入**。残余机制缺口见 R-23（单位合并/建筑变异、菌毯生长、Pylon 供能、蜘蛛雷/核弹、Larva/Egg、高低地视线阻挡），R-26 AI 未接入迷雾遮蔽，R-24 AI 平衡待标定。

## 工程关键约定（Phase 1 实测得出）
- Swift 6.4.3 Windows 采用 Toolchain/SDK 分离布局：`SDKROOT` 必须指向 Windows.sdk；PATH 需含 `Runtimes\6.4.3\usr\bin`（DLL）和 MSVC `link.exe` 目录；须清除大小写重复代理变量。全部封装于 `Tools/swift_env.ps1`。
- **所有 .ps1 脚本必须纯 ASCII（含注释）**：PowerShell 5.1 按 GBK 读取 UTF-8 中文会破坏语法。
- 命令入口：`Tools/check_environment.ps1`、`build.ps1`、`test.ps1`（均需 `powershell -ExecutionPolicy Bypass -File`）。
- `import Foundation` 在 Windows Swift 可用（JSON/文件 IO），非 Apple 专有框架，SharedCore 可用。
- 固定步长浮点边界已用相对 epsilon 修复（见 Simulation.swift / R-16）。
- **确定性序列化（R-19）**：GameState 手写 Codable，把 movements/economies/transports/aiStates/visionStates 字典按值自带 ID 升序编码为有序数组，`mapRules`、`scenarioState` 同样有序编码；不要改回合成 Codable（整数键字典编码顺序不定）。测试指纹用 `DeterministicFingerprint`。PlayerEconomy 的 playerID 须与字典键一致。
- **Phase 6 tick 顺序**：`tick → AI → 冷却 → 生产/建造/研究 → 可见性/探测 → 运输 → 移动 → 采集 → 战斗 → 技能/状态 → 战争迷雾 → 触发器/目标`；死亡（unitDestroyed）由「tick 开始存在的实体在本 tick 内被移除」判定；触发器 JSON 用扁平 `type` 字段（见 CampaignCoding.swift）；存档 `SaveSystem` 版本化 `.sortedKeys` 确定性 JSON，恢复时由 `campaignID + levelIndex` 重新绑定静态 `ScenarioDefinition`。
- **Phase 4 tick 顺序**：`tick → 冷却 → 生产/建造/研究 → 可见性/探测 → 运输 → 移动(A*) → 采集 → 战斗 → 技能/状态`；地面单位受 `rules.ramps` 悬崖约束，空军 A* 忽略地形通行与地面占格；菌毯仅加速 Zerg 地面单位，默认 `splashFriendlyFire=false`、`highGroundDamageBonus=0`。
- **Windows 测试 DLL 锁定（R-22）**：`Tools/test.ps1` 已支持隔离 scratch 目录回退；批量测试优先 `-j 1`，避免残留进程锁 `SharedCoreTests.dll`。
- **AI 与建造约定（Phase 5）**：AI 全部经 `Simulation` 命令门面下发，不直接改状态；每决策 tick 最多一条建造指令，优先级 补给 > 扩张 > 主建造顺序；`commandEngage` 仅在命令变化时重发移动/攻击，避免低速单位进度清零；`ProductionSystem.issueBuild` 预分配 ID 必须推进 `nextEntityID`。
- **reset 基线（R-25）**：初始化后通过 `spawnEntity`/`addResourceNode`/`enableAI` 布置场景后，必须调用 `Simulation.captureInitialState()`，否则 `reset()` 还原空初始状态；`enableAI/disableAI` 已同步初始快照。
- 移动只在 `Simulation.stepOneTick()` 内按 tick 推进，速度单位为"格/tick"；帧率通过 advance(elapsed:) 切分，不影响模拟结果。
- 空间查询为线性扫描（R-20，Phase 2 性能测试 500 次~0.21s），后续可换空间哈希。
- **Windows Swift 排障（R-21）**：若 `swift-frontend` 在 `LibcOverlayShims.h` 触发 Clang `DeclModule` 断言，先删 `SharedCore/.build` 模块缓存并以 `-j 1` 重编，勿误判为源码错误。
- **交货落点**：工人不能进入建筑占格；`MiningSystem.dropoffPoints` 取建筑外围一圈可通行格作为交货点，锁定单位由 `MovementSystem` 跳过。

## 说明书关键约束
- 源说明书：`C:\Users\System32\Downloads\StarCraftt—IPad Edition.docx`（18 章，924 段）。
- Phase 0 只做技术研究 + 8 份文档，不开发游戏；禁止假功能、禁止虚假 iPad 验收、禁止功能残缺演示版。
- 版权红线：不打包/提取暴雪原版素材，优先占位素材。

## 目录
- `SharedCore/` 唯一核心（SwiftPM）：Configuration/Data/State/Simulation（Phase 1）+ World/Economy/Movement/Pathfinding（Phase 2）+ Content/Combat/Production/Abilities（Phase 3）+ MapRules/AStarPathfinder/VisibilitySystem/TransportSystem（Phase 4）+ AI（Phase 5）+ Campaign/FogOfWarSystem/MapMetadata（Phase 6）。
- `Data/` JSON 数据（`content/{terran,protoss,zerg}.json`、`maps/test_map_01.json`、`test_map_04.json`、`test_map_06_mission01/02.json`、`campaigns/test_campaign.json` 自制地图与战役）；`Platforms/iPadApp/` Xcode 工程骨架；`Tests/TestVectors/` 跨平台向量预留（空）；`Tools/` 自动化脚本；`Verification/` 一次性验证探针（非产品）。
- `Documentation/` 存放 Phase 0 八份文档 + 交付链报告 + Phase 1/2/3/4/5/6 报告与架构 + 构建说明 + `PHASE3_VISUAL_PREVIEW.html` + `BuildReports/` 真实日志（build/test_phase1.log、phase2.log、phase3_allraces.log、phase4.log / test_phase4_final.log、phase5.log / test_phase5_final.log、phase6.log / test_phase6_final.log）。
- `.workbuddy/memory/` 存放工作日志（按日期）与本文件。

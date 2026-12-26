# DEVELOPMENT_ROADMAP.md — 开发路线图

> 文档版本：v0.12（2026-12-25 Phase 8 兼容性与优化完成后更新）
> 生成日期：2026-12-13，更新：2026-12-25
> 状态：**Phase 0–8 全部完成并通过 Windows 实测**（175 tests, 0 failures；结构校验 403 checks, 0 errors）；Mac/Xcode 实机构建与 iPad 验收待后期执行
> 阶段划分沿用说明书第十四章，未做删减；但 Phase 1 执行内容按用户 2026-12-13 任务书重定义为"核心工程地基"
> 重要：说明书第十四章明确"项目必须分阶段推进，不能一次生成全部游戏代码"；第十八章明确"Phase 0 完成后暂停，不要自动进入 Phase 1"。本路线图**尊重该约束**。
>
> **最终原则（用户拍板，最高优先级）**：Windows 负责开发，Mac（如果必要）负责最终 Apple 平台构建，iPad 只负责接收成果和验收。用户可在项目后期借一台 Mac；现在无需购买 Mac，也不参与日常开发。
> - Windows 完成全部日常开发、逻辑编译、自动化测试；尽可能不依赖真机。
> - 源码从第一天保持**标准 Xcode 工程结构 + SwiftPM 依赖 + Assets.xcassets**，确保借来的 Mac 上一次构建成功，避免后期大规模重构。
> - KXBuild 等第三方编译工具仅可研究，**不作为强制依赖**（用户明确决定）。
> - 交付链技术与就绪清单见 `IPAD_DELIVERY_PIPELINE.md`。

## 1. 阶段总览（说明书第十四章 → 执行顺序）

| 阶段 | 名称 | 核心交付 | 本阶段是否执行 |
|---|---|---|---|
| Phase 0 | 技术研究 | 八份文档 + 环境/可行性结论 | ✅ 已完成 |
| Phase 1 | 核心工程基础建设 | 唯一 Swift SharedCore、固定步长框架、数据结构、JSON 数据系统、XCTest、Xcode 骨架、自动化脚本 | ✅ **已完成（Windows 实测 20 tests 全过）** |
| Phase 2 | 基础 RTS 世界系统 | 地图/地形/占格/经济/移动/BFS 寻路 + 确定性 | ✅ **已完成（Windows 实测 74 tests 全过）** |
| Phase 3 | 三大种族完整内容 | 全部单位/建筑/科技/升级/技能 | ✅ **已完成（Windows 实测 102 tests 通过）** |
| Phase 4 | 完整战斗与地图机制 | 高低地、隐形、探测、Burrow、运输、空军、状态、复杂寻路 | ✅ **已完成（Windows 实测 118 tests 通过）** |
| Phase 5 | AI 系统 | 多难度电脑玩家 | ✅ **已完成（Windows 实测 134 tests 通过）** |
| Phase 6 | 战役与自定义地图 | 地图系统、触发器、任务目标、战役框架、存档（含战争迷雾可见格补齐） | ✅ **已完成（Windows 实测 151 tests 通过）** |
| Phase 7 | 完整 iPad 体验 | 完整 HUD、触控、音效、动画、设置、存档 | ✅ **已完成（Windows 实测 166 tests；Apple 源码待 Mac 构建）** |
| Phase 8 | 兼容性与优化 | 空间哈希、AI 迷雾遮蔽、跨平台向量、长时运行/大规模战斗/异常恢复测试、Mac 构建就绪加固 | ✅ **已完成（Windows 实测 175 tests 全过；结构校验 403 项）** |

## 2. Phase 0 完成清单（本次交付的验收对照）

说明书第十四章 Phase 0 交付 8 份文档，第十八章列 16 项任务。对照如下：

| 说明书要求 | 本 Phase 0 覆盖情况 |
|---|---|
| 阅读说明书 | ✅ 已通读 924 段 |
| 检查 Windows 实际环境 | ✅ WINDOWS_ENVIRONMENT.md（实测数据） |
| 检查 Swift 编译环境 | ✅ 未安装，已记录 |
| 检查 SDL3 | ✅ 未安装，已记录 |
| 检查 Python / Git | ✅ 3.13.14 / 2.55 可用 |
| 研究完整单位/建筑/技能/科技清单 | ⚠️ 部分完成：Terran/Zerg/伤害/地图已核实；Protoss 清单抓取被反爬拦截，列【待研究】 |
| 研究原版机制与地图系统 | ✅ 伤害公式、地图格式已核实；高低地等精确规则列【待研究】 |
| 研究 Swift Playgrounds 限制 | ✅ Apple 官方/论坛已核实，关键项列【待实测 iPad】 |
| 设计 SharedCore | ✅ ENGINE_ARCHITECTURE.md |
| 设计 Windows SDL3 测试端 | ✅ 以 Python 测试端落地（因 SDL3 缺失，理由见 TECHNICAL_FEASIBILITY.md） |
| 设计 iPad SpriteKit 版本 | ✅ IPAD_CONTROLS.md、ENGINE_ARCHITECTURE.md |
| 评估合法素材方案 | ✅ ASSET_PIPELINE.md |
| 制作 8 份文档 | ✅ 本次全部交付 |
| 风险清单 + 真实可行性结论 | ✅ RISK_REGISTER.md、TECHNICAL_FEASIBILITY.md |
| Phase 0 后暂停 | ✅ 本次不进入 Phase 1 |
| 报告（已研究/已验证/未验证/需用户操作/版权风险/Phase 1 计划） | ✅ 见本次交付的最终报告 |

## 3. 决策点状态

| 编号 | 决策 | 状态 |
|---|---|---|
| D1 | SharedCore 语言路线 | ✅ **已定：单一 Swift SharedCore**（见 GAME_CORE_DECISION.md）；原"路线 A 双实现"作废，Windows 实测编译/测试已通过 |
| D4 | Protoss 清单与存疑单位复核 | ✅ **已解决**：Phase 3 用 unitstatistics.com / broodwar.live / ggdb.ru 多源交叉核实三族全部数据，见 `PHASE3_DATA_SOURCES.md` v2.0 |
| D8 | 分发账号（免费 ID 侧载 vs $99 TestFlight） | ⏳ 留到后期出包时 |
| D11 | 渲染方案 | ✅ 保持 SpriteKit（Phase 1 仅渲染协议接口，未实现画面） |

> 说明：原 D2（Windows 装 Swift/SDL3）、D3（横屏需 iPad 实测）、D5/D6/D7/D9/D10（KXBuild / Windows 本地出 IPA）因本次决定**已作废**——最终构建走后期借来的 Mac + Xcode，横屏由标准 `Info.plist` 控制，KXBuild 不作强制依赖。剩 D8（分发账号）留到后期。

## 4. 版本里程碑（说明书第十六章，示例）

v0.1 基础窗口与地图 → v0.2 选择与移动 → v0.3 寻路 → v0.4 基础战斗 → v0.5 经济 → v0.6 建造与生产 → v0.7 三族内容 → v0.8 AI → v0.9 地图与触发器 → v1.0 完整基础体验。**实际进度以验收结果为准**（说明书 16）。

## 5. Phase 1 完成情况（2026-12-13，已验收）

Phase 1 按用户任务书重定义为"核心工程基础建设"，已全部完成，真实结果见 `PHASE1_COMPLETION_REPORT.md`：
1. ✅ 正式工程结构：SharedCore/、Data/、Platforms/iPadApp/、Tests/、Tools/、Documentation/ 全部建立。
2. ✅ 唯一 Swift SharedCore：5 基础模块 + DataLoader，零 Apple UI/渲染框架依赖。
3. ✅ 固定步长框架：tick 编号/确定性入口/暂停/继续/重置，浮点边界已修复。
4. ✅ JSON 数据系统：game_config.json/players.json + DataError 校验与错误报告，数据代码分离。
5. ✅ XCTest：20 用例覆盖全部 8 类要求场景，Windows Swift 6.4.3 真实执行 **20/20 通过**。
6. ✅ 确定性测试：3/3 通过（状态指纹逐字节比较）。
7. ✅ iPad Xcode 骨架：标准 .xcodeproj + 本地 SwiftPM 包引用 + 横屏 Info.plist + Assets + 渲染协议接口（静态校验通过；Mac 实机构建留待后期）。
8. ✅ 自动化脚本：build/test/check_environment/swift_env.ps1，适配 Swift 6.4.3 Windows（SDKROOT/PATH/MSVC/代理变量）。

## 5.1 Phase 2 完成情况（2026-12-13，已验收）

按用户 Phase 2 任务书完成"基础 RTS 世界系统"，真实结果见 `PHASE2_COMPLETION_REPORT.md` / `PHASE2_ARCHITECTURE.md`：
1. ✅ Map：GridMap 网格/世界坐标转换、边界检查、初始化与重置。
2. ✅ Terrain：5 类地形、通行性、高度等级、视野扩展点（数据结构，不接入模拟）。
3. ✅ Map Loading：JSON 地图（cells+overrides）、校验、明确错误；自制 `test_map_01.json`（无版权问题）。
4. ✅ Entity Spatial：Footprint 占地（单位/建筑可配置）、占格/碰撞检查。
5. ✅ Economy：矿物/气体、人口、正式接口、不足拒绝且原子。
6. ✅ Movement：目标/状态/tick 推进/速度配置/边界与占格检查；帧率无关。
7. ✅ Pathfinding：PathFinding 协议 + BFS 实现；障碍/不可通行/无路径明确返回。
8. ✅ 确定性：任务书 6 项要求全部测试通过；发现并修复整数键字典序列化不确定缺陷（R-19，GameState 自定义 Codable）。
9. ✅ XCTest：74/74 通过（Phase 1 的 20 项全部保留）。
10. ✅ 性能：4 项实测数据记录，满足"不在每 tick 重建地图"。

**Phase 2 未做（按任务书边界）**：完整三族单位/建筑、战斗/伤害/护甲、科技树、AI、战争迷雾、触发器、原版素材、完整渲染。

## 5.2 Phase 3 当前状态（2026-12-25 已完成三族完整内容并通过验收）

- 范围：按说明书第十四章「Phase 3：三大种族完整内容」执行，先完成 Terran 垂直切片，再补齐 Protoss / Zerg。
- 交付：三族数据 `Data/content/{terran,protoss,zerg}.json`（合计 91 单位/建筑、79 升级/科技、22 技能）；内容模型与加载器扩展；按种族划分的升级线与全部 22 项技能真实效果；状态效果与战斗/移动交互；三族采集、生产、升级、技能、确定性测试。
- **实测结果**：`Tools/build.ps1` 与 `Tools/test.ps1` 全部通过，**102 tests, 0 failures**（旧基线 74 + Terran 16 + 三族 12）；三族完整流程确定性 2/2。R-21 已关闭（模块缓存损坏）。
- 详见 `PHASE3_COMPLETION_REPORT.md`、`PHASE3_ARCHITECTURE.md`、`PHASE3_DATA_SOURCES.md`、`BuildReports/build_phase3_allraces.log`、`test_phase3_allraces.log`。

## 5.3 Phase 4 完成情况（2026-12-25 已完成完整战斗与地图机制并通过验收）

- 范围：按说明书第十四章「Phase 4：完整战斗和地图机制」执行，11 项机制全部落地并有独立测试覆盖。
- 交付：`MapRules` 地图特殊规则、`AStarPathfinder` 确定性 A*、`VisibilitySystem` 隐形/探测/潜地可见性、`TransportSystem` 装载/卸载/空投/坠毁释放、`Phase4State`；高地视野/射程/近战限制、悬崖与坡道、菌毯加速、空军越障、溅射距离衰减与可选友伤、资源耗尽自动改采；新增 `Data/maps/test_map_04.json`，扩展 `terran.json` / `protoss.json` 隐形技能。
- **实测结果**：`Tools/build.ps1` BUILD_EXIT=0，`Tools/test.ps1` **118 tests, 0 failures**（旧基线 102 + Phase 4 新增 16），三族综合对战与 `GameState` 有序 Codable 往返/指纹确定性 2/2。`Tools/test.ps1` 增加隔离构建目录回退，规避 Windows 残留测试进程锁定 DLL。
- 详见 `PHASE4_COMPLETION_REPORT.md`、`PHASE4_ARCHITECTURE.md`、`BuildReports/build_phase4.log`、`test_phase4_final.log`。

## 5.5 Phase 5 完成情况（2026-12-25 已完成 AI 系统并通过验收）

- 范围：按说明书第十四章「Phase 5：AI 系统」执行，实现 easy / medium / hard 三档确定性电脑玩家。
- 交付：`AIDifficulty`/`AIParameters`、`AIBuildPlan`（三族策略键位）、`AIController`（采集/防守/补给/扩张/建造/生产/研究/进攻）、`AIFacade`；`GameState.aiStates` 有序 Codable；`Simulation.captureInitialState()`；修复 `ProductionSystem.issueBuild` 同 tick 预分配 ID 覆盖问题。
- **实测结果**：`Tools/build.ps1` BUILD_EXIT=0，`Tools/test.ps1` **134 tests, 0 failures**（旧基线 118 + Phase 5 新增 16），三族 AI 独立闭环、AI vs AI 对战、难度梯度与 reset 重跑确定性全部通过。
- 详见 `PHASE5_COMPLETION_REPORT.md`、`PHASE5_ARCHITECTURE.md`、`BuildReports/build_phase5.log`、`test_phase5_final.log`。

## 5.6 Phase 6 完成情况（2026-12-25 已完成战役与自定义地图并通过验收）

- 范围：按说明书第十四章「Phase 6：战役与自定义地图」执行，并补齐 R-23 登记的战争迷雾可见格缺口。
- 交付：`MapMetadata` 出生点/资源锚点、`FogOfWarSystem` 每玩家可见格/已探索格、`ScenarioSystem` 触发器（6 事件/7 条件/9 动作）、`ObjectiveSystem` 6 类任务目标、`CampaignLoader`/`CampaignRunner`、`SaveSystem` 版本化存档、`CampaignFacade`；新增 `Data/campaigns/test_campaign.json` 3 关与 2 张自制地图。
- **实测结果**：`Tools/build.ps1` BUILD_EXIT=0，`Tools/test.ps1` **151 tests, 0 failures**（旧基线 134 + Phase 6 新增 17），自制测试战役 3 关端到端、存档恢复与确定性/Codable 往返全部通过。
- 详见 `PHASE6_COMPLETION_REPORT.md`、`PHASE6_ARCHITECTURE.md`、`BuildReports/build_phase6.log`、`test_phase6_final.log`。

## 5.7 Phase 7 完成情况（2026-12-25 已完成完整 iPad 体验并通过 Windows 实测）

- 范围：按说明书第十四章「Phase 7：完整 iPad 体验」执行，新增平台无关 `SharedPresentation` 表现层，并实现 iPad SpriteKit/SwiftUI/AVFoundation 完整界面与触控。
- 交付：`CameraState`、`SelectionState`、`TouchGestureRouter`、`SnapshotBuilder`、`HUDViewModel`、`CommandRouter`、`SelectionResolver`、`AudioCueBus`/`AnimationTimeline`、`GameSettings`/`SettingsStore`、`GameSessionController`；iPad `GameHost`、`GameScene`、`MapCanvasView`、`AudioEngine` 与完整 `ContentView`；`FrameExporter` 与 `PHASE7_VISUAL_PREVIEW.html`。
- **实测结果**：`Tools/build.ps1` + `Tools/test.ps1` **151 tests, 0 failures**；`Tools/build_presentation.ps1` + `Tools/test_presentation.ps1` **15 tests, 0 failures**；合计 **166 tests, 0 failures**。真实核心导出 6 帧（tick 0→900）可视化预览；Apple 平台源码静态校验通过，Mac 实机构建待验证（R-17）。
- 详见 `PHASE7_ARCHITECTURE.md`、`PHASE7_COMPLETION_REPORT.md`、`PHASE7_VISUAL_PREVIEW.html`、`BuildReports/test_presentation_final.log`。

## 5.8 Phase 8 完成情况（2026-12-25 已完成兼容性与优化并通过 Windows 实测）

- 范围：按说明书第十四章「Phase 8：兼容性与优化」执行，关闭 R-20（空间占格线性扫描）与 R-26（AI 迷雾信息遮蔽），补齐稳定性、异常恢复与跨平台确定性回归。
- 交付：`SpatialHash.swift`（`OccupancyIndex`）、`ProductionSystem.issueBuild` 索引路径、`Simulation.currentOccupancies` 纳入待建建筑占位、`AIController.aiCanSee`；`AbilitySystem.cast` 修复 `.unknownAbility` 不可达缺陷；`Phase8MechanismTests`（4 项）、`Phase8StressTests`（4 项）、`Tests/TestVectors/phase8_vector.json`（指纹 `954fa0e28594b620`）、`Tools/verify_structure.py`、`PHASE8_ARCHITECTURE.md`、`PHASE8_COMPLETION_REPORT.md`。
- **实测结果**：`SharedCore` **159 tests, 0 failures**；`SharedPresentation` **16 tests, 0 failures**；合计 **175 tests, 0 failures**；`verify_structure.py` **403 checks, 0 errors**；真实核心 6 帧导出与可视化预览同步更新。性能：占格查询 500 次/169 占位由 `0.3146s` 降至 `0.0033s`；双 Hard AI 1200 tick `2.117s`；120 单位 300 tick `1.944s`。
- **Mac 构建就绪加固**：关闭 R-18（`GENERATE_INFOPLIST_FILE = NO`，版本升至 `0.8.0`）；修复 3 处 iPad 层风险（HUD 三类型 `Identifiable`、`QuartzCore` 显式导入、多指触控事件按 ID 排序）；产出 `MAC_BUILD_GUIDE.md`、`IPAD_ACCEPTANCE_CHECKLIST.md`、`ExportOptions.plist`。
- **诚实边界**：R-17（Mac 实机构建）、R-23（进阶形态机制缺口）、R-24（AI 胜率统计标定）、R-08/R-13（60 FPS 与真机触控）继续登记，未宣称已验证。
- 详见 `PHASE8_COMPLETION_REPORT.md`、`PHASE8_ARCHITECTURE.md`、`MAC_BUILD_GUIDE.md`、`IPAD_ACCEPTANCE_CHECKLIST.md`、`BuildReports/test_phase8_final.log`、`BuildReports/test_presentation_phase8.log`。

## 5.9 后续工作（超出 Phase 0–8，待用户决策）

- 在借来的 Mac 上按 `MAC_BUILD_GUIDE.md` 执行首次 `xcodebuild`、签名与出包，并由用户按 `IPAD_ACCEPTANCE_CHECKLIST.md` 完成 iPad 真机验收（R-17/R-02/R-13/R-14）。
- 机制缺口（R-23）：单位合并/建筑变异、菌毯动态生长、Pylon 供能场、蜘蛛雷/核弹实体、Larva/Egg 中间形态、高低地视线阻挡。
- AI 胜率统计标定（R-24）与真机 60 FPS 性能实测（R-08）。

## 6. 交付纪律（说明书 15、16、17）

- 每个版本独立编号；交付 ZIP 含 Sources/Resources/Tests/Documentation/CHANGELOG.md/BUILD_INSTRUCTIONS.md/VERSION.txt。
- 不覆盖旧版本（先备份）；不凭"能启动"宣布完成；不假装运行未运行的测试；不假装能远程操作用户 iPad。

## 7. 相关文档

- TECHNICAL_FEASIBILITY.md、RISK_REGISTER.md、GAME_COMPATIBILITY.md

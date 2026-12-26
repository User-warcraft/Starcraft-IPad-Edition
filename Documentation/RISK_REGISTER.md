# RISK_REGISTER.md — 风险清单

> 文档版本：v0.9（2026-12-25 Phase 8 完成后 + Mac 构建就绪度加固）
> 生成日期：2026-12-13，更新：2026-12-25
> 状态：**持续维护**；每条风险标注编号、等级、证据、缓解措施、当前状态
> 等级定义：高 = 可能违反说明书验收原则或阻塞阶段推进；中 = 影响质量/进度但可控；低 = 可后续处理
>
> 历史修订：v0.2 主交付路径改为"Windows 日常开发 + 后期借 Mac 最终构建"；Swift Playgrounds 路线废弃（R-03/R-05/R-09/R-10 关闭）；KXBuild 降为可选研究（R-11/R-12）；新增 Mac 构建就绪度（R-15）。v0.3（Phase 1）：R-01 已解决、R-07 作废、新增 R-16/R-17/R-18。v0.4（Phase 2）：R-16 已复测通过；新增 R-19（已修复）、R-20。v0.4.1（Phase 3）：R-21 关闭、R-06 三族数值核实完成。
> v0.5（Phase 4）：R-06 高低地/溅射规则核实完成；R-19 经 Phase 4 全字段 Codable 往返复验；新增 R-22（DLL 锁定，已缓解）、R-23（机制缺口）。
> v0.6（Phase 5）：R-22 复现并由隔离目录回退稳定处理；新增 **R-24 AI 难度平衡未做胜率标定**、**R-25 reset 基线需显式捕获（已缓解）**。
> v0.7（Phase 6）：R-23 战争迷雾可见格表已补齐（其余进阶形态缺口顺延）；新增 **R-26 AI 决策未接入迷雾信息遮蔽**。
> v0.8（Phase 8）：**R-20 空间占格哈希优化已关闭**、**R-26 AI 迷雾信息遮蔽已关闭**；R-22 隔离目录回退在 Phase 8 再次验证；R-24 完成长时/大规模压测但仍未做胜率统计标定。
> 本次 v0.9（Mac 构建就绪度加固）：**R-18 显式 Info.plist 冲突已关闭**；修复 3 处 iPad 层潜在编译/确定性问题（HUD 类型 `Identifiable`、`QuartzCore` 显式导入、多指事件排序）；产出 `MAC_BUILD_GUIDE.md`、`IPAD_ACCEPTANCE_CHECKLIST.md`、`ExportOptions.plist`；结构校验增强至 403 项。R-17 仍待 Mac 实测。

## 高风险

### R-01 跨平台共享核心语言/工具链缺失【已解决】
- **描述**：Phase 0 时 Windows 无 Swift；用户从官网安装 Swift 6.4.3 后已解决。
- **等级**：低（已解决）
- **证据**：Swift 6.4.3 (x86_64-unknown-windows-msvc) 已装；SharedCore 在 Windows `swift build`/`swift test` 实测通过（BUILD_INSTRUCTIONS.md）。
- **缓解**：Toolchain/SDK 分离布局需 SDKROOT + PATH + 代理变量清理，已封装 Tools/swift_env.ps1。
- **状态**：✅ 已解决（Phase 1）。

### R-02 iPad 端无法在 Windows 上验收
- **描述**：本环境无法运行 SpriteKit/SwiftUI/iOS SDK。任何来自本环境的"iPad 已验证"结论都是虚假验收，违反说明书 1.2 第 10 条、17 章。
- **等级**：高（合规风险）
- **证据**：Windows 无 Apple 框架；说明书明确禁止虚假验收。
- **缓解**：iPad 验收明确列为"用户执行"，提供清晰步骤；本环境只交付代码/数据/文档并如实标注未验证。
- **状态**：已识别，缓解措施已写入各文档。

### R-04 版权与素材合规
- **描述**：原版图像/音效/音乐/地图/剧情受版权保护；正版购买不等于可提取再用。违规打包违反说明书 1.3、8.1。
- **等级**：高（法律与合规风险）
- **证据**：说明书 1.3 明确红线。
- **缓解**：ASSET_PIPELINE.md 分层策略（L0 占位优先）、原版素材默认禁止、读取用户自带地图的许可边界由用户确认。
- **状态**：方案已记录；具体素材取舍待用户决定。

### R-15 Mac 构建就绪度（后期借机构建的一次性成功风险）【本次新增】
- **描述**：用户后期借来的 Mac 需"一次构建成功"。若项目过程中形成只能在特定工具（如 KXBuild）下工作的私有工程结构，或依赖/资源/构建脚本未随代码维护，到最后才发现无法在标准 Xcode 下构建，将被迫大规模返工。
- **等级**：高（用户明确要求"避免最后才发现需要大规模重构"）
- **证据**：用户本次决定第 5、6 条。
- **缓解**：
  - 源码从第一天按**标准 Xcode 工程结构**组织（`.xcodeproj`/`.xcworkspace` + SwiftPM 依赖 + `Assets.xcassets`），Mac 上可直接打开。
  - 依赖版本锁定（`Package.resolved` 入库），避免依赖本机全局安装。
  - 维护 `build.sh` / `xcodebuild` 命令清单与 `ExportOptions.plist`；进入后期产出 `MAC_BUILD_GUIDE.md`。
  - Windows 侧定期做工程结构校验，防止腐化（见 IPAD_DELIVERY_PIPELINE.md 3.1 就绪清单）。
- **状态**：从项目初期持续维护，进入最终构建阶段前核验。

## 中风险

### R-06 原版机制精确数值不完整【Phase 3/4 已核实主体，近似项留档】
- **描述**：Phase 0 对 Protoss 清单、技能数值、高低地规则、Independent/Splash 伤害类型等标为【待研究】。若直接开发会把猜测当兼容。
- **等级**：中→低（主体已核实；剩余近似均显式标注，不冒充原版精确值）
- **证据**：GAME_COMPATIBILITY.md 第 8 节；`PHASE3_DATA_SOURCES.md` v2.0（三族 91/79/22 多源交叉核对）；`PHASE4_ARCHITECTURE.md` 第 3 节（高低地、溅射衰减、隐形/探测/运输口径）。
- **缓解**：逐项列出待研究清单；进入对应阶段前核实并建数据表；遵循说明书 1.2 第 11 条"不猜测后宣称兼容"。速度、采集/交货耗时、能量回复、Zergling 人口等节奏近似与简化规则均在数据源文档逐条标注。
- **状态**：✅ 主干已解决（Phase 3/4）；剩余近似项留档，待 Phase 8 精细校准。

### R-07 双语言模拟的一致性与确定性【已作废】
- **描述**：原路线 A（Swift + Python 双实现）的一致性风险已不存在——用户确定唯一正式核心为单一 Swift SharedCore，Python 不作第二引擎。
- **等级**：低（已作废）
- **证据**：GAME_CORE_DECISION.md；Phase 1 实测单一 Swift 核心在 Windows 编译+20 测试通过。
- **缓解**：以唯一 Swift 核心 + 状态指纹确定性测试（DeterminismTests 3/3）替代跨平台对齐。
- **状态**：✅ 已作废（决策收敛）。

### R-08 性能达标风险
- **描述**：iPad 上 200/500 单位大规模战斗帧率无实测数据；本环境也不适合做性能基准。
- **等级**：中（影响 Phase 8 验收）
- **证据**：WINDOWS_ENVIRONMENT.md；说明书 13 要求 60 FPS 目标与压力测试。
- **缓解**：架构内置对象池、寻路预算、增量迷雾、分帧行为更新（ENGINE_ARCHITECTURE.md 7 节）；压力场景内建；在用户 iPad 上实测记录报告。
- **状态**：未验证，缓解设计已就位。

### R-13 开发期无真机画面验证
- **描述**：用户要求 iPad 只做最终验收、不参与开发期验证；Windows 侧无 iOS 模拟器，无法看到真实运行画面。问题可能到最终 iPad 验收阶段才暴露。
- **等级**：中（影响缺陷发现时机，不阻塞交付）
- **证据**：Windows 无 Apple 框架；新开发模式要求。
- **缓解**：Windows 端靠核心逻辑编译 + 单元测试 + 数据校验保证正确性；iPad 验收前提供自测清单；接受取舍。
- **状态**：已识别，属新模式的预期取舍。

### R-14 Apple 签名账号与证书门槛
- **描述**：最终构建出可安装 .ipa 与安装到 iPad 需 Apple 账号：免费 ID 签名 7 天有效需重签；TestFlight/上架需 $99/年付费账号。
- **等级**：中（成本与流程门槛）
- **证据**：Apple Developer 官网 + 2026 年实践资料。
- **缓解**：验收期用免费 ID + Sideloadly（零成本）或付费 TestFlight（体验好）；决策 D8 留到后期，不阻塞当前研究。
- **状态**：待用户后期决策。

### R-16 固定步长浮点边界确定性【Phase 1 新增，已缓解】
- **描述**：`tickDuration = 1/tickHz`（如 0.1）无法被二进制浮点精确表示，累积时间映射 tick 时在边界（0.099999...<0.1）会丢失一个 tick，破坏确定性。Phase 1 测试中实测复现（testTickAdvanceByElapsedTime 曾失败）。
- **等级**：中（影响长期确定性，已缓解）
- **证据**：SimulationTests 首次运行 2 failures；修复后 20/20 通过。
- **缓解**：Simulation.advance 引入相对 epsilon（duration*1e-9）并钳制残余负值；Phase 2 已接入移动/经济子系统并做 60fps vs 30fps 长跨度指纹对比（Phase2DeterminismTests 通过）。
- **状态**：✅ 已缓解并经 Phase 2 复测通过。

### R-19 整数键字典序列化不确定【Phase 2 新增，已修复】
- **描述**：`GameState` 的 `movements: [EntityID: MovementState]`、`economies: [PlayerID: PlayerEconomy]` 用字典存储。Swift `JSONEncoder` 把整数键字典编码为**键值交替数组**，顺序取决于哈希顺序——"状态相同但序列化字节不同"，破坏状态指纹、跨平台回放与存档哈希。
- **等级**：中（影响确定性/回放正确性；已修复）
- **证据**：Phase 2 指纹测试曾 3 项失败（字节数相同、内容顺序不同）；临时诊断测试定位差异在 `movements` 首元素键顺序。
- **缓解**：`GameState` 手写 `Codable`——编码时按值自带 ID 升序转有序数组（键嵌入 `MovementState.entityID` / `PlayerEconomy.playerID`），解码时重建字典；新增 `testCodableRoundTrip` 保证往返无损；测试辅助 `DeterministicFingerprint` 规范化 JSON 指纹。
- **状态**：✅ 已修复并经 Phase 3/4 全字段复验——`GameState` 的 `mapRules`、`transports` 同样纳入有序编码；`Phase4ComprehensiveTests` 的 Codable 往返与状态指纹确定性 2/2 通过。

### R-20 空间占格查询线性扫描【Phase 2 新增 · Phase 8 已关闭】
- **描述**：`SpatialSystem.collides` 每次构建 `Set(placement.occupiedCells)` 并遍历所有已存在占位的所有格，复杂度 O(占位数×格数)。大量建筑（数百）时空间查询成本上升。
- **等级**：低（已关闭）
- **证据**：Phase 2 基线 200 占位上 500 次查询 ~0.21s（Debug）；Phase 8 `Phase8MechanismTests.testOccupancyIndexEquivalenceAndSpeedup` 实测 169 占位 / 500 次查询：线性 `0.3146s` → `OccupancyIndex` `0.0033s`（约 95×），且逐项结果等价。
- **关闭措施**：新增 `SpatialHash.swift`（`OccupancyIndex` 格→实体 ID 映射），`ProductionSystem.issueBuild` 接收索引，`Simulation.issueBuild` 单次建索引；`Simulation.currentOccupancies` 补齐待落地建筑占位，消除同 tick 建造重叠隐患。
- **状态**：✅ **已关闭（Phase 8，159/159 通过）**。

### R-21 Swift 6.4 Windows 编译期 Clang shim 断言崩溃【Phase 3 新增 · 已关闭】
- **描述**：Phase 3 首次 `swift build` 时 `swift-frontend` 在解析 `Windows.sdk/usr/lib/swift/shims/LibcOverlayShims.h` 触发 `Assertion failed: DeclModule && "hidden decl has no owning module"`（SemaLookup.cpp:1851）；同时构建命令被安全策略拦截。
- **根因**：`SharedCore/.build/out/ModuleCache.noindex` 模块缓存损坏（存在失效 `.pcm.lock`），非业务源码或 SDK 缺陷。
- **关闭证据**：清理 `SharedCore/.build` 后采用 `swift build -j 1` 干净重建，断言完全消失；修复 3 处真实 Swift 编译错与 2 处逻辑失败后，`Tools/build.ps1` 与 `Tools/test.ps1` 均通过（90 tests, 0 failures）。见 `BuildReports/build_phase3.log`、`test_phase3.log`。
- **缓解/预案**：后续若复现同类 Clang shim 断言，先清 `SharedCore/.build` 并低并行度（`-j 1`）重编，不要误判为源码问题。
- **状态**：**已关闭（2026-12-25）**。

### R-22 Windows 残留测试进程锁定 DLL【Phase 4 新增 · 已缓解】
- **描述**：Windows 下 `swift test` 偶发残留 `SharedCoreTests` 进程占用 `SharedCoreTests.dll`，导致后续链接报 `permission denied`，标准 `Tools/test.ps1` 无法完成验证。
- **等级**：低（环境工具问题，不影响核心正确性；已缓解）
- **证据**：Phase 4 测试迭代中复现一次，结束残留 PID 后即恢复；改用 `--scratch-path .build_p4` 隔离目录可完全绕开。
- **缓解**：`Tools/test.ps1` 已增加隔离构建目录回退（主目录失败时自动用独立 scratch 目录重跑）；批量测试优先顺序执行（`-j 1`）。
- **状态**：✅ 已缓解，Phase 4 118/118、Phase 5 134/134、Phase 8 159/159 均通过隔离目录回退完成验证（见 `BuildReports/test_phase4_final.log`、`test_phase5_final.log`、`test_phase8_final.log`）。

### R-23 进阶形态机制缺口【Phase 4 新增，Phase 5/6 部分顺延 · v0.8.1 更新】
- **描述**：Phase 6 已补齐每玩家可见格/已探索格（战争迷雾表）；剩余缺口为单位合并（Archon/Dark Archon）、单位变异（Lurker/Guardian/Devourer，当前直接生产）、建筑变异（Sunken/Spore，当前直接建造）、菌毯动态生长与 Pylon 供能场、蜘蛛雷/核弹实体（当前仅有升级键/建筑壳）、Larva/Egg 中间形态、**Interceptor（Carrier 因此零输出）与 Scarab（Reaver 以直接武器简化）**、高低地视线阻挡。若被误当作"完整 Brood War 兼容"会违反说明书 1.2 第 11 条。
- **等级**：中（影响玩法完整度，按阶段边界留待 Phase 9）
- **证据**：`PHASE4_ARCHITECTURE.md` 第 5 节、`PHASE6_ARCHITECTURE.md` 第 6 节、`PHASE3_DATA_SOURCES.md` 第 2/3 节；**v0.8.1 逐项五级分类清单见 `CONTENT_GAP_AUDIT.md`**（独立验收整改产出，含每个对象的 JSON 与核心实现证据）。
- **缓解**：所有缺口在架构/完成报告中显式列明，不宣称已实现；可见格表已交付并通过迷雾/战役条件测试。
- **状态**：战争迷雾可见格 ✅ 已解决（Phase 6，151/151 通过）；其余已登记（v0.8.1 补全 Interceptor/Scarab/变异细节），按后续阶段推进。

### R-24 AI 难度平衡未做胜率标定【Phase 5 新增】
- **描述**：三档 AI 的策略参数（决策间隔、兵力阈值、扩张/升级开关）已形成清晰梯度并通过命令吞吐与行为测试，但尚未在真实多局对战中标定胜率与节奏平衡。
- **等级**：低→中（影响最终游戏体验，不阻塞阶段验收）
- **证据**：`PHASE5_ARCHITECTURE.md` 第 3 节、`PHASE5_COMPLETION_REPORT.md` 第 5 节。
- **缓解**：所有策略参数集中在 `AIDifficulty.parameters`，可按实测数据集中调参而不改动决策逻辑；Phase 8 已完成双 Hard AI 1200 tick 长跑（2.117s，存档往返与重复运行指纹一致）及 120 单位 × 300 tick 大战压测（1.944s，生命/护盾/能量有限非负）。
- **状态**：稳定性压测 ✅ 已完成；胜率统计标定仍未执行，继续登记为后续可选优化。

### R-25 Simulation.reset 基线需显式捕获【Phase 5 新增 · 已缓解】
- **描述**：`Simulation.initialState` 在 `init` 时冻结；若初始化后通过 `spawnEntity` / `addResourceNode` / `enableAI` 布置场景，`reset()` 只会还原空初始状态，导致重置后行为与首次运行不一致。
- **等级**：低（已缓解，但需遵守调用约定）
- **证据**：Phase 5 reset 确定性测试首次失败（reset 后实体数为 0，指纹 7222 vs 18421 字节）。
- **缓解**：新增 `Simulation.captureInitialState()`；`enableAI`/`disableAI` 同步初始快照；测试与场景布置代码在全部初始实体/资源/AI 注册完成后必须调用 `captureInitialState()`。
- **状态**：✅ 已缓解，Phase 5 reset 重跑确定性通过。

### R-26 AI 决策未接入战争迷雾信息遮蔽【Phase 6 新增 · Phase 8 已关闭】
- **描述**：Phase 6 已实现每玩家可见格/已探索格，但 `AIController` 仍基于全量实体状态做采集/建造/攻防决策，未过滤不可见敌方单位；玩家侧与触发器已正确应用迷雾。
- **等级**：低（已关闭）
- **证据**：`PHASE6_ARCHITECTURE.md` 第 6 节、`Phase8MechanismTests.testAIFogOfWarInformationMasking`。
- **关闭措施**：`AIController` 新增 `aiCanSee(_:playerID:in:catalog:)`，在 `detectThreats` 与 `launchAttack` 过滤不可见敌方单位；`fogEnabled == false` 时保持 Phase 5 已验收行为不变。
- **状态**：✅ **已关闭（Phase 8，159/159 通过）**。

### R-17 Xcode 工程未在 Mac 实机构建【Phase 1 新增 · Phase 8 更新】
- **描述**：.xcodeproj 包含 7 个 SwiftUI/SpriteKit 源文件、2 个本地 SwiftPM 包引用（`../../../SharedCore` 与 `../../SharedPresentation`，相对 `.xcodeproj` 目录）与 `../../../Data` 资源目录；经 `Tools/verify_structure.py` 静态校验（403 项全过，括号配平、对象 ID 全定义、路径可达、Info.plist 与 ExportOptions.plist 合法、版本一致、Identifiable 合规），但 Windows 无 Xcode，未真正 xcodebuild。首次在借来的 Mac 上构建仍可能遇到 SDK/签名/资源拷贝差异。
- **等级**：中（后期构建的一次性风险）
- **证据**：Windows 175 tests + 403 结构检查；`PHASE8_COMPLETION_REPORT.md`、`MAC_BUILD_GUIDE.md`。
- **缓解**：保持标准 Xcode 14+ 结构 + 正确相对包路径 + 显式 `Info.plist`；已完成三项 Mac 构建风险静态修复：
  1. `HUDViewModel.swift` 中 `SelectionCard`/`HUDCommand`/`HUDObjective` 声明 `Identifiable`，修复 `ContentView.swift` 无 `id:` 的 `ForEach` 编译错误，并新增 XCTest 编译期回归保护；
  2. `GameHost.swift` 显式 `import QuartzCore`（`CADisplayLink`）；
  3. `MapCanvasView.swift` 将 `Set<UITouch>` 按触控 ID 升序排序，保证多指事件顺序确定。
  同时产出 `MAC_BUILD_GUIDE.md`、`IPAD_ACCEPTANCE_CHECKLIST.md`、`ExportOptions.plist`，结构校验已覆盖这些就绪项。
- **状态**：已识别，缓解措施就位，待后期 Mac 实测验证。

### R-18 Xcode Info.plist 生成冲突【Phase 1 新增 · 已关闭】
- **描述**：工程同时提供显式 `Resources/Info.plist`（含横屏配置）并设 `GENERATE_INFOPLIST_FILE=YES`，Mac 构建可能出现 Info.plist 冲突告警或横屏设置被覆盖。
- **等级**：低（已关闭）
- **证据**：project.pbxproj target buildSettings（Debug/Release 均设 `GENERATE_INFOPLIST_FILE = NO`）；`Tools/verify_structure.py` 校验 Info.plist 存在、XML 合法、版本与 `MARKETING_VERSION` 一致、仅横屏方向。
- **关闭措施**：统一使用显式 `StarCraftPad/Resources/Info.plist`，关闭自动生成；校验脚本固化该约束，防止回退。
- **状态**：✅ **已关闭（Mac 构建就绪度加固）**。

### R-11 KXBuild 作为第三方工具的风险【降级重写】
- **描述**：KXBuild 可在 Windows 原生编译出 .ipa，但是第三方商业工具、非 Apple 官方、无模拟器、文档未明确 SpriteKit/iPad 支持。若误把它作为强制依赖，会引入工具链与兼容性风险。
- **等级**：中→低（用户已明确"不强制依赖"，主路径为 Mac Xcode，故降级）
- **证据**：KXBuild GitHub/官网已核实；用户本次决定第 2、3 条。
- **缓解**：不安装、不纳入构建流程、不基于它做架构决策；工程始终以标准 Xcode/Mac 路径为准；仅后期作为"借 Mac 不便时的备选"做有限研究。
- **状态**：已按用户决定降级为非强制依赖。

## 低风险 / 已不适用

### R-12 SpriteKit / iPad 目标在 KXBuild 下未验证【本次降级】
- **描述**：原担心 KXBuild 不支持 SpriteKit/iPad。主路径改为 Mac Xcode 后，SpriteKit 与 iPadOS 目标均为 Xcode 官方支持，此项不再是交付链阻塞。
- **等级**：低（仅在把 KXBuild 当备选时才需验证）
- **证据**：用户决定主路径为借 Mac + Xcode。
- **缓解**：若后期考虑 KXBuild 备选再实测；当前按 Xcode 路径设计（决策 D11 建议保持 SpriteKit）。
- **状态**：已降级。

### R-03 Swift Playgrounds 无法强制横屏【已不适用】
- **描述**：Playgrounds 路线已废弃，本风险不再适用。横屏改由标准 Xcode 工程的 `Info.plist`（`UISupportedInterfaceOrientations`）控制，可正常锁定。
- **等级**：低（已不适用，保留作历史记录）
- **状态**：关闭。

### R-05 Swift Playgrounds 资源加载限制【已不适用】
- **描述**：Playgrounds 路线已废弃。标准 Xcode 工程用 `Assets.xcassets` 管理资源，无此限制。
- **等级**：低（已不适用）
- **状态**：关闭。

### R-09 Swift Playgrounds SDK 滞后【已不适用】
- **描述**：Playgrounds 路线已废弃。最终构建走 Mac Xcode，可用当前 SDK。
- **等级**：低（已不适用）
- **状态**：关闭。

### R-10 后台音频不可用【已不适用】
- **描述**：Playgrounds 无 Background Modes 的限制不再适用；标准 Xcode 工程可按需申请后台音频能力。是否使用由游戏设计决定（说明书未要求后台播放）。
- **等级**：低（已不适用）
- **状态**：关闭。

## 风险—文档映射

| 风险 | 相关文档 |
|---|---|
| R-01/R-02 | TECHNICAL_FEASIBILITY.md、BUILD_INSTRUCTIONS.md |
| R-04 | ASSET_PIPELINE.md |
| R-06 | GAME_COMPATIBILITY.md |
| R-07 | GAME_CORE_DECISION.md |
| R-08 | ENGINE_ARCHITECTURE.md |
| R-11/R-12/R-13/R-14/R-15 | IPAD_DELIVERY_PIPELINE.md |
| R-16/R-17/R-18 | PHASE1_ARCHITECTURE.md、PHASE1_COMPLETION_REPORT.md、BUILD_INSTRUCTIONS.md、MAC_BUILD_GUIDE.md、IPAD_ACCEPTANCE_CHECKLIST.md、Tools/verify_structure.py |
| R-19/R-20 | PHASE2_ARCHITECTURE.md、PHASE2_COMPLETION_REPORT.md、PHASE4_COMPLETION_REPORT.md、PHASE8_ARCHITECTURE.md、PHASE8_COMPLETION_REPORT.md、SpatialHash.swift |
| R-21 | PHASE3_ARCHITECTURE.md、PHASE3_DATA_SOURCES.md |
| R-22/R-23 | PHASE4_ARCHITECTURE.md、PHASE4_COMPLETION_REPORT.md、PHASE5_ARCHITECTURE.md、PHASE8_COMPLETION_REPORT.md、Tools/test.ps1 |
| R-24/R-25 | PHASE5_ARCHITECTURE.md、PHASE5_COMPLETION_REPORT.md、PHASE8_COMPLETION_REPORT.md、Simulation.swift |
| R-26 | PHASE6_ARCHITECTURE.md、PHASE6_COMPLETION_REPORT.md、PHASE8_ARCHITECTURE.md、PHASE8_COMPLETION_REPORT.md、FogOfWarSystem.swift、AIController.swift |
| 全部 | DEVELOPMENT_ROADMAP.md |

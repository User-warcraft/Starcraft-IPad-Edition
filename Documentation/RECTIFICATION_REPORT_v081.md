# RECTIFICATION_REPORT_v081.md — v0.8 独立验收整改报告

> 整改依据：独立验收方《StarCraft: iPad Edition v0.8 独立验收整改任务书》（2026-12-26）
> 整改版本：v0.8 → v0.8.1（定点整改）
> 遵守约束：**未进入 Phase 9、未大规模重构、未覆盖/删除现有成果；v0.8 原始 ZIP（`Starcraft_IPad_Edition_v0.8_review.zip`，SHA256 `d37f498b…`）保持原样作为验收基线**
> 平台诚实声明：**macOS 测试未真实执行**（当前无 Mac）；Linux 结果由独立验收方在其环境复验（修正路径后 159/159）；本报告所有"通过"仅指 Windows 实测，**不得将 Linux 通过冒充 macOS 或 iPad 通过**

## 1. P1 修复跨平台测试数据路径（最高优先级）✅

**问题**：3 个测试文件硬编码 `C:/WorkBuddy/Starcraft IPad Edition/...` 绝对路径，导致 Linux 79/159 失败。

**方案**：新增统一助手 `TestPaths`（与库内已有 `Phase6TestSupport`/`Phase8StressTests` 的 `#filePath` 模式一致），从编译期源码路径上溯四级定位项目根，拼接 `Data/` 相对路径；无任何开发机绝对路径；测试场景、断言、核心逻辑零改动。

**修改文件（4 个）**：

| 文件 | 修改说明 |
|---|---|
| `SharedCore/Tests/SharedCoreTests/TestPaths.swift` | **新增**。`projectRoot`（`#filePath` 上溯四级）/`dataRoot`/`contentDirectory`/`map(_:)`/`content(_:)` 五个定位入口 |
| `SharedCore/Tests/SharedCoreTests/Phase3TestSupport.swift` | `contentURL`/`contentDirectory` 两处绝对路径 → `TestPaths.content("terran.json")` / `TestPaths.contentDirectory` |
| `SharedCore/Tests/SharedCoreTests/Phase4TestSupport.swift` | `mapURL` 绝对路径 → `TestPaths.map("test_map_04.json")` |
| `SharedCore/Tests/SharedCoreTests/MapLoaderTests.swift` | `testLoadTestMapFromDisk` 内绝对路径 → `TestPaths.map("test_map_01.json")`，仅注释更新 |

**全库排查**：对全部 `Tests/**/*.swift` 检索 `fileURLWithPath`/`currentDirectoryPath`/相对路径字面量——剩余用法仅为 `#filePath`（平台无关）与 `NSTemporaryDirectory()`（各平台临时目录，语义正确），**无其他硬编码路径**。Windows 工具脚本（`Tools/*.ps1`）保留显式根传参属 Windows 开发脚本，非测试代码，未改动。

**验收结果（Windows 实测）**：
- SharedCore：**159 tests, 0 failures**（日志 `BuildReports/test_v081_sharedcore.log`；首轮为已知 Windows DLL 文件锁，`Tools/test.ps1` 隔离 scratch 重试通过——与 v0.8 基线行为一致）
- SharedPresentation：**16 tests, 0 failures**（日志 `BuildReports/test_v081_presentation.log`，零警告）
- 跨平台同一套测试源码：✅（路径全部动态定位）
- Linux：由独立验收方复验（其临时副本修正路径后 159/159；v0.8.1 后应可直接运行，请复验）
- macOS：**未执行**

附带：修复 `AllRacesSystemsTests.swift:89` 预存编译警告（`if let z = zealot` → `if zealot != nil`，不影响断言）。

**2026-12-26 复验补充（独立验收指出的问题）**：初版 v0.8.1 的 `test_v081_sharedcore.log` 生成于上述警告修复之前，日志与最终源码不一致。已在**最终源码**上重跑 SharedCore 全量测试：**159 tests, 0 failures，零编译警告**，并重新生成 `test_v081_sharedcore.log`。另按复验方 Linux 编译发现，移除 `Phase8MechanismTests.swift` `testCorruptedSaveRecovery` 中未使用变量 `let cat = try Phase6TestSupport.catalog()`（该测试不使用目录数据，移除不改变测试行为；该文件第 48/74 行的同名变量在各自测试中有使用，保留）。**因源码有变更，v0.8.1 ZIP 重新打包，SHA256 已更新，见本报告末尾**；此两处均为测试代码清理，游戏核心零改动。所有 v0.8.1 日志文件已统一转为 UTF-8 编码（此前 PowerShell 输出为 UTF-16，跨平台阅读不便）。

## 2. P2 清理过时架构文档 ✅

原则：**历史文档不篡改内容，统一加醒目"已废弃/已变更"横幅指向现行决策**，防止误读。

**修改文件（5 个）**：

| 文件 | 修改说明 |
|---|---|
| `Documentation/ENGINE_ARCHITECTURE.md` | 顶部加"历史文档·已被取代"横幅：双引擎/Python 模拟器/Swift Playgrounds 均已废弃且从未实现；指向 `GAME_CORE_DECISION.md` 与现行 Xcode 工程结构；注明第 3/4/5/6/7 节原则仍有效 |
| `Documentation/TECHNICAL_FEASIBILITY.md` | 横幅：本文"无 Swift 编译器"前提已改变（Swift 6.4.3 已装，175 tests 实测），"双端共享 Swift 核心不可执行"结论不再成立 |
| `Documentation/IPAD_CONTROLS.md` | 横幅：Playgrounds 路线废弃，横屏由显式 Info.plist 控制；触控设计原则仍有效 |
| `Documentation/ASSET_PIPELINE.md` | 横幅：版权红线与程序化素材原则有效并已落地；Playgrounds 资源限制讨论不再适用 |
| `Documentation/WINDOWS_ENVIRONMENT.md` | 横幅：环境已变化（Swift 已装）；"没有 Mac/iPad 仅 Playgrounds"表述过时 |

**未改动**：`GAME_CORE_DECISION.md`、`RISK_REGISTER.md`、`PHASE1/2_ARCHITECTURE.md` 等中对旧方案的否定性陈述本就正确，无需处理。

## 3. P2 三族内容缺口审计 ✅（新增文档）

**新增文件（1 个）**：

| 文件 | 内容 |
|---|---|
| `Documentation/CONTENT_GAP_AUDIT.md` | 91 条单位/建筑 + 79 升级 + 25 技能逐类核对；点名对象五级分类：Spawn Broodling ✅已实现；Spider Mine ⚠️有接口无效果（仅升级键）；Nuke ⚠️有建筑壳未实现；Interceptor/Scarab/Larva/Egg/Cocoon/单位变异/建筑变异 ❌未实现（含证据：全库无 `morphFrom` 字段、Carrier 零武器）；高低地视线阻挡 ⚠️部分实现；并明确"不属于当前兼容范围"清单与 Phase 9 优先级建议 |

**联动修改（1 个）**：`Documentation/RISK_REGISTER.md` R-23 条目更新——补全 Interceptor/Scarab/变异细节，交叉引用审计文档。

**声明**：本任务仅核对与分类，未新增任何 JSON 记录、未虚构机制。

## 4. P3 同步验收文档 ✅

**修改文件（2 个）**：

| 文件 | 修改说明 |
|---|---|
| `Documentation/PHASE8_COMPLETION_REPORT.md` | 版本 v1.0→v1.1：验收项统一为 **28 项（A1–A20 + B1–B8）**；头部加 v0.8.1 修订记录与"macOS/iPad 未真实执行"诚实声明；下一步建议交叉引用 `CONTENT_GAP_AUDIT.md` |
| `Documentation/IPAD_DELIVERY_PIPELINE.md` | 验收清单条目 20 项 → 28 项（清单版本 v1.0 → v1.1） |

（`DEVELOPMENT_ROADMAP.md`/`PHASE2_*` 中的"20 项"指 Phase 1 单元测试数量，与验收清单无关，未改动。）

## 5. 交付物清单

| # | 要求 | 状态 |
|---|---|---|
| 1 | 保留 v0.8 原始 ZIP | ✅ `Starcraft_IPad_Edition_v0.8_review.zip` 未动 |
| 2 | 新整改版本 ZIP | ✅ `Starcraft_IPad_Edition_v0.8.1_review.zip` |
| 3 | 修改文件清单与逐文件说明 | ✅ 本报告第 1–4 节（共新增 2 文件、修改 13 文件，含复验补充的 2 处测试代码清理） |
| 4 | Windows SharedCore 完整测试日志 | ✅ `Documentation/BuildReports/test_v081_sharedcore.log`（159/0） |
| 5 | SharedPresentation 完整测试日志 | ✅ `Documentation/BuildReports/test_v081_presentation.log`（16/0） |
| 6 | 结构校验日志 | ✅ `Documentation/BuildReports/structure_check_v081.log`（403 checks, 0 errors） |
| 7 | SHA256 | ✅ 终版 v0.8.1 ZIP 的 SHA256 随交付消息提供（哈希无法写入其自身校验的包内；日志/源码终态对齐后的重打包，初版 `be2cd60d…` 已作废） |
| 8 | macOS 是否真实执行 | ❌ **未执行**（无 Mac；不宣称通过） |
| 9 | Linux ≠ macOS ≠ iPad | ✅ 明确：Linux 为独立验收方环境复验；macOS/iPad 待真实构建 |

**等待独立复验；复验通过前不进入 Phase 9。**

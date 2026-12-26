# PHASE8_COMPLETION_REPORT.md — Phase 8 兼容性与优化完成报告

> 文档版本：v1.1（2026-12-26 v0.8.1 整改：修复跨平台测试硬编码路径、过时架构文档加废弃横幅、内容缺口审计、验收项统一为 28 项）
> 依据：说明书第十四章「Phase 8：兼容性与优化」、`RISK_REGISTER.md` R-20/R-22/R-24/R-26
> 验证环境：Windows 11 + Swift 6.4.3（x86_64-unknown-windows-msvc）
> 结论：**Phase 8 已完成并通过 Windows 全量实测**；R-20、R-26 关闭，R-17/R-23/R-24 如实保留
> ⚠️ **macOS/iPad 测试未真实执行**：本报告全部数字仅来自 Windows 实测，Linux 由独立验收方复验（修正路径后 159/159），macOS 与 iPad 待真机验证，不得由其他平台结果推代。

## 1. 实测结果总览

| 项目 | 结果 |
|---|---|
| `SharedCore` 单元测试 | **159 tests, 0 failures**（`BuildReports/test_phase8_final.log`） |
| `SharedPresentation` 单元测试 | **16 tests, 0 failures**（`BuildReports/test_presentation_phase8.log`） |
| 合计 | **175 tests, 0 failures** |
| 结构一致性与 Mac 就绪校验 | **403 checks, 0 errors**（`Tools/verify_structure.py`） |
| 跨平台确定性向量 | `expectedFingerprint = 954fa0e28594b620`，双次运行一致 |
| 真实核心帧导出 | `Tools/export_frames.ps1` 通过，6 帧（tick 0→900）|
| 可视化预览 | `PHASE7_VISUAL_PREVIEW.html` 已按最新帧重新生成（247,758 字节） |

### 性能实测（Debug 构建，Windows）

| 场景 | 实测 |
|---|---|
| 占格查询：500 次 / 169 占位 | 线性 `0.3146s` → 空间哈希 `0.0033s`（约 **95×** 加速） |
| 双 Hard AI × 1200 tick（40 秒游戏时间） | `2.117s`，终局实体数 12，存档往返与重复运行指纹一致 |
| 120 单位（60 vs 60）× 300 tick | `1.944s`，生命/护盾/能量均有限且非负，重复运行指纹一致 |

## 2. 本阶段交付与修改

### 2.1 新增文件

| 文件 | 用途 |
|---|---|
| `SharedCore/Sources/SharedCore/World/SpatialHash.swift` | `OccupancyIndex` 确定性空间哈希（格坐标 → 占位实体 ID）、`SpatialSystem` 索引重载；关闭 R-20 |
| `SharedCore/Tests/SharedCoreTests/Phase8MechanismTests.swift` | 4 项机制测试：索引等价与性能、待建建筑占位、AI 迷雾遮蔽、损坏存档恢复 |
| `SharedCore/Tests/SharedCoreTests/Phase8StressTests.swift` | 4 项压力/跨平台测试：确定性向量、双 Hard AI 长跑、120 单位大战、异常输入健壮性 |
| `SharedCore/Tests/TestVectors/phase8_vector.json` | 跨平台输入向量与锁定指纹 `954fa0e28594b620` |
| `Tools/verify_structure.py` | 结构一致性与 Mac 就绪校验（零 Apple 框架依赖、无第二套模拟引擎、JSON/plist 合法性、Xcode 对象与相对路径、源文件括号配平、Info.plist/ExportOptions.plist 与版本一致、SwiftUI `Identifiable` 合规） |
| `Documentation/PHASE8_ARCHITECTURE.md` | Phase 8 架构与优化说明 |
| `Documentation/PHASE8_COMPLETION_REPORT.md` | 本报告 |
| `Documentation/MAC_BUILD_GUIDE.md` | 借来的 Mac 首次 Xcode 构建、签名、导出 .ipa 的分步指南与排错表 |
| `Documentation/IPAD_ACCEPTANCE_CHECKLIST.md` | iPad 真机验收 28 项清单（A1–A20 + B1–B8 UI 原版化）与结果回填模板 |
| `Platforms/iPadApp/ExportOptions.plist` | `xcodebuild -exportArchive` 导出配置（development / automatic signing） |

### 2.2 修改文件

| 文件 | 变更 |
|---|---|
| `SharedCore/Sources/SharedCore/Simulation/Simulation.swift` | `currentOccupancies(catalog:)` 纳入 `productionStates` 中尚未落地的建筑占位；`issueBuild` 构建一次 `OccupancyIndex` 传入 `ProductionSystem.issueBuild` |
| `SharedCore/Sources/SharedCore/Production/ProductionSystem.swift` | `issueBuild` 新增可选 `occupancyIndex` 参数，保留原线性路径兼容既有调用方 |
| `SharedCore/Sources/SharedCore/AI/AIController.swift` | `detectThreats` / `launchAttack` 过滤 `aiCanSee(...)`；`fogEnabled == false` 时行为不变；关闭 R-26 |
| `SharedCore/Sources/SharedCore/Abilities/AbilitySystem.swift` | 修复 `.unknownAbility` 永不可达的缺陷：拆分「技能键不存在 → `.unknownAbility`」与「单位不具备该技能 → `.abilityUnavailable`」 |
| `SharedCore/Tests/SharedCoreTests/Phase8StressTests.swift` | 异常输入测试补充 `.abilityUnavailable` 断言，覆盖两条错误分支 |
| `Platforms/SharedPresentation/Tests/SharedPresentationTests/Phase7ComprehensiveTests.swift` | 消除 `#NoUsage` 编译警告（`_ = session.process(...)`） |
| `Platforms/SharedPresentation/Sources/SharedPresentation/HUDViewModel.swift` | `SelectionCard`/`HUDCommand`/`HUDObjective` 声明 `Identifiable`，修复 `ContentView` 无 `id:` 的 `ForEach` 在 Mac 上的编译错误 |
| `Platforms/SharedPresentation/Tests/SharedPresentationTests/Phase7MechanismTests.swift` | 新增 `testHUDModelsConformToIdentifiable` 编译期回归保护（16 tests） |
| `Platforms/iPadApp/StarCraftPad.xcodeproj/project.pbxproj` | `GENERATE_INFOPLIST_FILE = NO` 关闭 R-18；`MARKETING_VERSION` 升至 `0.8.0` |
| `Platforms/iPadApp/StarCraftPad/Resources/Info.plist` | `CFBundleShortVersionString` 升至 `0.8.0` |
| `Platforms/iPadApp/StarCraftPad/Sources/GameHost.swift` | 显式 `import QuartzCore`（`CADisplayLink`） |
| `Platforms/iPadApp/StarCraftPad/Sources/MapCanvasView.swift` | 多指 `Set<UITouch>` 按触控 ID 升序排序，保证事件顺序确定 |
| `Platforms/iPadApp/StarCraftPad/Sources/ContentView.swift` | 版本号显示更新至 `0.8.0` |
| `Documentation/IPAD_DELIVERY_PIPELINE.md` | 指向已产出的 `MAC_BUILD_GUIDE.md` 与 `IPAD_ACCEPTANCE_CHECKLIST.md` |
| `Documentation/DEVELOPMENT_ROADMAP.md` | 更新 Phase 8 为已完成、测试总数与风险状态 |
| `Documentation/RISK_REGISTER.md` | 关闭 R-20/R-26，记录 R-24 压测进展与剩余风险 |
| `Documentation/BuildReports/phase7_frames.json`、`Documentation/PHASE7_VISUAL_PREVIEW.html` | 按 Phase 8 核心重新导出并同步预览 |

## 3. 关键问题与修复

1. **Phase 8 唯一失败用例 `testInvalidInputsDoNotCorruptState`**：`AbilitySystem.cast` 把「未知技能键」与「单位不能使用技能」合并为一个 guard，导致 `.unknownAbility` 从未返回。拆分为两个 guard 后，原断言通过，并新增 `.abilityUnavailable` 断言覆盖正常分支；Phase 4 既有测试（眩晕态返回 `.abilityUnavailable`）保持通过。
2. **构建日志留存**：`Tools/test.ps1` 首轮遇 Windows DLL 锁（R-22），自动回退至隔离目录 `.build_verify` 完成 159/159 验证，该回退机制已稳定。
3. **帧导出差异**：Phase 8 的核心改动（待建建筑占位、AI 迷雾遮蔽）使任务场景帧内容较 Phase 7 有合理变化；已重新导出并同步可视化预览，画面实体数正常（开局 5 单位 / 4 资源点，tick 900 训练后 6 单位）。

## 4. 诚实边界与剩余风险

- **R-17（中）**：Windows 静态校验 403 项全过，但尚未在借来的 Mac 上执行真实 `xcodebuild` 与 iPadOS 运行验收。R-18 已关闭（显式 Info.plist），并修复了 3 处 iPad 层潜在编译/确定性问题，Mac 构建就绪度产物已齐备。
- **R-23（中）**：单位合并/建筑变异、菌毯动态生长、Pylon 供能场、蜘蛛雷/核弹实体、Larva/Egg 中间形态、高低地视线阻挡仍未实现，属内容扩展，继续登记。
- **R-24（低→中）**：已通过双 Hard AI 1200 tick 与 120 单位大战稳定性压测，但未做多局胜率统计标定，继续登记。
- **R-08 / R-13（中）**：60 FPS 与真机触控帧率仍待 iPad 最终验收实测。

## 5. 下一步建议（供用户决策）

Phase 0–8 全部完成，Windows 侧可验证的工程与测试已收敛（175 tests + 403 结构检查全过），Mac 构建指南与 iPad 验收清单也已产出。**建议下一步**：等待用户借到 Mac，按 `MAC_BUILD_GUIDE.md` 完成首次 `xcodebuild`、签名与出包，并由用户按 `IPAD_ACCEPTANCE_CHECKLIST.md` 完成 28 项真机验收（A1–A20 + B1–B8）；若用户希望先补齐 Brood War 进阶机制（R-23，见 `CONTENT_GAP_AUDIT.md`）或做 AI 胜率统计标定（R-24），也可指定优先级继续在 Windows 侧开发。

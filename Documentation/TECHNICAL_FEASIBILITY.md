# TECHNICAL_FEASIBILITY.md — 技术可行性报告

> ⚠️ **历史文档 · 部分结论已被取代（2026-12-26 独立验收整改时标注）**
> 本报告写于"环境无任何 Swift 编译器"的前提之下。该前提后来改变：用户安装了官方 Swift 6.4.3（Windows），D1 决策已由 `GAME_CORE_DECISION.md` 正式拍板为 **Swift 单一核心（SharedCore）**，且已在 Windows 实测通过（175 tests）。文中"双端共享 Swift 核心当前不可执行"的结论**不再成立**；Swift Playgrounds 相关限制亦随"标准 Xcode 工程"路线废弃而不再适用。保留本文仅为记录决策依据。

> 文档版本：v0.1（Phase 0）
> 生成日期：2026-12-13
> 状态：**研究完成，结论为"有条件可行"**；关键前置决策 D1 尚未由用户拍板
> 说明：本报告的"已验证"指来自 Apple 官方资料/开发者论坛 DTS 工程师答复，或本次环境实测；"未验证"指缺乏可运行环境，必须在用户 iPad 或后续环境实测

## 1. 结论摘要

项目目标（完整复刻 StarCraft: Brood War 到 iPad）在**技术上不存在根本性障碍**，但存在三条必须先解决的前置风险，否则会直接违反说明书的验收原则：

1. **跨平台共享核心的语言/工具链问题（决策 D1）**：说明书 2.4 要求 SharedCore 与渲染层分离，2.3 建议 Windows 端也用 Swift。但实测 Windows 环境**没有任何 Swift / C / C++ 编译器，也没有 SDL3**。iPad 端又必须在 Swift Playgrounds 内跑 Swift。因此"双端共享 Swift 核心"在**当前环境不可执行**，必须二选一（详见第 4 节）。
2. **Swift Playgrounds 的横屏锁定问题（风险 R-03）**：说明书 9.4 要求横屏，但 Swift Playgrounds 应用**不提供 Info.plist**，多个开发者论坛帖（含 2025-12 的帖子）显示无法像 Xcode 那样强制锁定方向。这可能导致"竖屏下界面错乱"——而说明书明确禁止残缺体验。需在用户 iPad 上实测当前版本的应对方案（SwiftUI 检测方向 + 全屏提示，或 `supportedInterfaceOrientations` 的可用路径）。
3. **iPad 端无法在 Windows 上验收（风险 R-02）**：本环境无法编译/运行任何 Apple 框架。所有 iPad 端结论只能是"设计意图"，不能是"已验证通过"。说明书 1.2 第 10 条要求明确禁止虚假验收。

**Phase 0 判定**：架构思路可行；**不建议**在 D1 决策和横屏方案实证前进入 Phase 1 的代码开发。

## 2. 已验证的技术事实（含来源）

### 2.1 Swift Playgrounds 能力边界（来源：Apple 官方 + Apple Developer Forums DTS）

| 能力 | 结论 | 来源/证据 |
|---|---|---|
| 项目格式 | 使用 `.swiftpm`（Swift Package），**不能打开 `.xcodeproj`**；同一 `.swiftpm` 可在 Xcode 与 Playgrounds 双向打开 | Apple Developer Forums, DTS Engineer, thread 704162 |
| 支持构建 App 并上架 | Swift Playgrounds 4 可在 iPad 上构建 iPhone/iPad App 并提交 App Store Connect | Apple News, "Swift Playgrounds 4 now available" |
| UI 框架 | SwiftUI / SpriteKit 为纯代码框架，可在 Playgrounds 中使用；**不支持 Interface Builder / storyboard / nib** | thread 704162（DTS） |
| SDK 版本 | Playgrounds 的 iPad 版本**滞后于最新 iOS SDK**。截至 2026-01，DTS 明确表示 Playgrounds 4.6.x 未跟上 Xcode 26 的最新 API（如 FoundationModel / Liquid Glass 会编译失败） | Apple Developer Forums, thread 812429（DTS Engineer, 2026-01） |
| Capabilities | 通过 Playgrounds 的 capabilities 编辑器配置，**没有传统 Info.plist 文件**；Background Modes 不受支持 | thread 697971、728134 |
| 强制横屏 | 由于无 Info.plist，社区普遍反馈**无法在 Playgrounds 内锁定方向**；2025-12 仍有同类未解问题 | threads 704441、704543、717422、809372 |
| 资源添加 | 有开发者反馈"无法直接在 iPad 上给 playground 添加资源"导致 `SKSpriteNode(imageNamed:)` 取不到图片；后续版本存在 capabilities/资源加入方式，但**当前版本行为需用户在自己 iPad 上实测** | thread 132772（历史帖，标注为待复核） |

> 注：Apple 官方从未承诺 Playgrounds 可用于大型商业游戏开发。上述限制是客观事实，不构成"项目不可行"，但构成"必须按约束设计"的前提。

### 2.2 环境实测事实

见 `WINDOWS_ENVIRONMENT.md`。要点：Python 3.13.14 与 Git 2.55 可用；Swift/clang/gcc/SDL3 全部缺失；工作区为空。

### 2.3 原版机制可研究性（来源：公开资料库）

- **伤害系统**已有多来源一致的权威描述（StarCraft Wiki / Liquipedia / broodwar.live / starcraftai.com），公式可精确定义（详见 GAME_COMPATIBILITY.md 4.2）。
- **地图格式**已有完整开源实现与文档（scm-js、staredit.net wiki、SCRMaps）：`.scm/.scx` 是 MPQ 归档，内含 `staredit\scenario.chk`，由若干四字符 section 组成，`TRIG` 每条 2400 字节。格式可解析（详见 GAME_COMPATIBILITY.md 第 6 节）。
- 结论：说明书 1.2 第 11 条"无法确认的机制标记待研究"是**可执行**的——大量机制有公开、可交叉验证的依据，愿意投入研究即可转化为数据定义。

## 3. 已验证 vs 未验证能力矩阵

| 能力 | 状态 | 依据/缺口 |
|---|---|---|
| Windows 上运行 Python 测试/数据工具 | ✅ 已验证 | 本机 `python --version` = 3.13.14 |
| Git 版本管理 | ✅ 已验证 | 本机 `git --version` = 2.55 |
| Windows 上编译 Swift | ❌ 未验证（且当前不可执行） | 无 Swift 工具链 |
| Windows 上编译 C/C++ 或链接 SDL3 | ❌ 未验证（且当前不可执行） | 无 clang/gcc，无 SDL3 |
| Swift Playgrounds 构建并运行简单 App | ⏳ 待用户实测 | 依赖用户 iPad |
| Swift Playgrounds 中加载自定义图片/音效资源 | ⏳ 待用户实测 | 历史帖称不可直接添加，当前版本未验证 |
| Swift Playgrounds 强制横屏 | ⏳ 待用户实测，当前证据偏负面 | 无 Info.plist，多帖反馈无法锁定 |
| 后台音频（Background Modes） | ❌ 已验证不支持 | DTS 答复 thread 697971 |
| 读取/解析 Brood War 地图格式 | ✅ 研究层面已验证 | 开源实现与格式文档充分 |
| iPad 真机帧率（50/100/200/500 单位） | ❌ 未验证 | 无 iPad 环境 |

## 4. 决策点 D1：SharedCore 的实现语言（必须由用户拍板）

说明书 2.4 要求"SharedCore 与渲染层分离"，2.3 建议 Windows 与 iPad 共享 Swift 核心。结合实测，给出三条路线：

| 路线 | 做法 | 优点 | 代价 / 风险 |
|---|---|---|---|
| **A. 双语言共享规则数据**（推荐） | SharedCore 的规则以**纯数据**（JSON/CSV）+ 平台各自实现模拟器；Swift 端用 Swift，Windows 测试端用 Python，二者共享同一份数据表与测试向量 | 不依赖 Windows 装 Swift；立刻能用 Python 建测试；符合"数据驱动、集中存储"（说明书第三章）；跨平台一致性靠数据+测试向量保证 | 两份模拟器逻辑需同步，工作量增加；一致性需靠交叉测试维持 |
| **B. Windows 安装 Swift 工具链** | 在 Windows 装 Swift for Windows + SDL3，实现真正的 Swift 共享核心 | 一份核心代码；最贴合说明书原始建议 | 当前环境缺全部工具链；Swift on Windows 与 SDL3 集成成熟度未知；仍需用户授权安装 |
| **C. C/C++ 核心 + 双端绑定** | 核心用 C/C++，iPad 通过 Swift 桥接，Windows 用 SDL3 | 性能最好，生态成熟 | 与 Swift Playgrounds 的 SwiftPM 桥接复杂度高；当前无 C 编译器；偏离说明书 Swift 优先原则 |

**建议**：路线 A。它在本环境**今天就能启动**，且不牺牲说明书最核心的"数据驱动 + 集中定义 + 可测试"原则。路线 B 可作为后续优化项，待用户授权安装工具链后再评估。

## 5. 技术路线结论

- **iPad 端**：Swift（逻辑）+ SwiftUI（菜单/HUD）+ SpriteKit（2D 画面）+ Foundation（存档），AVFoundation 音效受"无后台模式"限制——游戏内前台播放可行，切后台中断需接受。全部在 Swift Playgrounds 的 `.swiftpm` 工程内实现。Metal 为可选项，Phase 0 不纳入。
- **Windows 测试端**：Python 3.13 实现规则模拟器 + 测试框架；如需可视化，后续再评估 SDL3（当前未安装）。
- **共享层**：以数据文件 + 测试向量为契约（路线 A），而非共享源码。
- **明确不做**：高清/经典切换（说明书 1.1 禁止）、Battle.net 兼容（说明书第十一章明确非必需）、伪造 iPad 验收结果（说明书 17 章禁止）。

## 6. 进入 Phase 1 的前置条件

1. 用户确认 D1 路线（建议 A）。
2. 用户在自己 iPad 上实测：Playgrounds 当前版本能否加载自定义资源、能否锁定横屏、能否运行一个最小 SpriteKit 场景——三项结果回填本文件与 IPAD_CONTROLS.md。
3. 本环境完成 Git 仓库初始化与目录骨架搭建。

## 7. 相关文档

- WINDOWS_ENVIRONMENT.md（实测数据）
- ENGINE_ARCHITECTURE.md（SharedCore 设计）
- IPAD_CONTROLS.md（横屏与触控方案）
- RISK_REGISTER.md（R-01/R-02/R-03）

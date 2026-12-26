# IPAD_DELIVERY_PIPELINE.md — iPad 交付链技术验证报告

> 文档版本：v0.3（2026-12-25 Phase 8 完成后补齐就绪清单产物）
> 生成日期：2026-12-13
> 任务：验证"Windows 开发 → Windows 测试 → Apple 平台构建 → iPad 安装验收"这条交付链，并确定稳健的交付策略
>
> **最终原则（用户拍板，最高优先级）**：Windows 负责开发，Mac（如果必要）负责最终 Apple 平台构建，iPad 只负责接收成果和验收。
> **关键决定**：用户可在项目后期借一台 Mac 完成编译/签名/生成安装包。因此：
> - 不要求现在实现 Windows 本地生成 IPA；
> - 不为绕开 Mac 而强行采用未经验证的第三方编译工具；
> - KXBuild 可研究，但**不得成为整个项目的强制依赖**；
> - 优先保证游戏核心、数据、资源和开发流程稳定，尽可能在 Windows 完成全部日常开发与自动化测试；
> - 从项目初期保持 iPad 构建所需的代码结构与平台兼容性，避免最后大规模重构；
> - 若最终需要 Mac，提前整理完整的 Xcode 工程、依赖、构建脚本和操作说明，确保可在借来的 Mac 上完成构建；
> - 现在无需购买 Mac，用户不参与日常开发。
>
> 本报告只做技术研究和验证，**不开发游戏、不安装工具链、不进入 Phase 1**，等用户批准。

---

## 1. 修订后的交付策略（结论先行）

**主路径：Windows 日常开发 + 后期借 Mac 做最终 Apple 构建。** 这条路径稳健、可控、 Apple 官方工具链原生产物，且不依赖任何未经验证的第三方工具。

```
[Windows - Hy4 日常开发，项目全程]
  架构设计 / 全部源码 / 数据 / 资源 / 逻辑单测 / 自动化校验 / 文档
  源码始终保持"标准 Xcode 工程 + SwiftPM 依赖"结构（可在 Mac 上直接打开）
        │  日常验证：Swift on Windows 编译核心逻辑 + Python 测试端 + 数据校验
        │  （渲染/触控/性能等真机项不在 Windows 验证，留给最终 iPad 验收）
        ▼
[项目后期 - 借来的 Mac，一次性最终构建]
  标准 Xcode 工程 → xcodebuild archive → 签名 → 导出 .ipa
        │  依赖：本报告第 4 节"Mac 构建就绪清单"提前备齐
        ▼
[ iPad - 用户仅验收 ]
  安装 .ipa（Sideloadly / TestFlight / 直装）→ 运行 → 画面/操作/性能/兼容性验收 → 反馈
```

**负责人划分**：Windows 开发全由 Hy4；Mac 最终构建由 Hy4 按操作说明执行或指导；iPad 接收/安装/验收全由用户。符合"用户只使用最终成果"。

---

## 2. Windows 端：日常开发能做什么（已验证）

| 能力 | 状态 | 依据 |
|---|---|---|
| 编写全部 Swift 源码 | ✅ | VS Code + Git 已具备；Swift 是平台无关语言 |
| Swift 核心逻辑编译/单测 | ✅ | Swift on Windows 官方支持（2020 起），最新 6.4 工具链成熟；Foundation/Dispatch 可用 |
| Python 测试端 / 数据工具 | ✅ | Python 3.13.14 已装；适合规则模拟、数据校验、测试向量 |
| 版本管理 / CI 脚本 | ✅ | Git 2.55 已装 |
| 保持 Xcode 兼容性 | ✅（设计约束） | 标准 `.xcodeproj` + SwiftPM 依赖，Mac 上可直接打开（见第 4 节） |
| iOS 真机运行 / 画面 / 触控 / 性能 | ❌ 不做 | 无 iOS SDK/模拟器；按新模式留给最终 iPad 验收 |

**关键**：Windows 端不追求"出 IPA"，而追求"核心正确 + 工程随时可在 Mac 上构建"。这是本次调整的重点。

---

## 3. Mac 端：最终 Apple 构建（后期借用，提前就绪）

- Mac 不是当前依赖，是**项目后期的最终构建节点**。
- 优势：Xcode 官方工具链，产物可靠、可复现、无第三方工具风险。
- 用户已明确可借 Mac；**当前无需购买**。
- 为了让"借来的 Mac"上构建一次成功，必须从项目初期就保持就绪（下一节）。

### 3.1 Mac 构建就绪清单（从项目初期持续维护）

| 就绪项 | 要求 | 维护方式 |
|---|---|---|
| 标准 Xcode 工程 | `.xcodeproj` 或 `.xcworkspace`，非私有格式；能在 Xcode 直接打开 | 源码目录从第一天就按标准结构组织 |
| SwiftPM 依赖 | 用 `Package.swift` 声明，版本锁定（`Package.resolved` 提交入库） | 避免依赖本机全局安装 |
| 资源目录 | `Assets.xcassets` 标准结构；占位素材可代码生成 | 与代码一同版本管理 |
| 构建脚本 | `build.sh` / `xcodebuild` 命令清单，参数化 scheme/config/导出方式 | 随代码更新，Mac 上一键执行 |
| 签名配置说明 | Bundle ID、Team ID、证书类型、描述文件放置位置 | 写进 BUILD_INSTRUCTIONS.md |
| 导出配置 | `ExportOptions.plist`（app-store / ad-hoc / development） | 随工程提交 |
| 操作说明 | 从零到 .ipa 的分步文档，含常见错误排查 | ✅ 已产出 `MAC_BUILD_GUIDE.md`（v1.0） |
| iPad 验收清单 | 28 项真机验收（A1–A20 + B1–B8）与结果回填模板 | ✅ 已产出 `IPAD_ACCEPTANCE_CHECKLIST.md`（v1.1） |
| 导出配置 | `ExportOptions.plist` | ✅ 已产出 `Platforms/iPadApp/ExportOptions.plist` |
| 兼容性验证 | 定期在 Windows 侧做编译检查/静态校验，确保工程结构不腐化 | 每次提交跑校验脚本 |

---

## 4. Apple 账号与签名门槛（最终构建/安装需面对）

来源：Apple Developer 官网 + 2026 年实践资料。

| 分发方式 | 账号要求 | 签名有效期 | 适合本项目？ |
|---|---|---|---|
| 免费 Apple ID + 侧载（Sideloadly/AltStore） | 免费 | 7 天，到期重签（数据不丢） | ✅ 验收期零成本够用；需每周重签是代价 |
| Ad Hoc / 开发签名直装 | 付费 Developer（$99/年）或免费账号 | 付费 1 年 / 免费 7 天 | ✅ 把 .ipa 装到指定 iPad |
| TestFlight | 付费 Developer（$99/年） | 90 天/构建 | ✅ 体验最好、无需数据线，但需付费账号 |
| App Store 上架 | 付费 $99/年 + 审核 | — | ⏳ 非本项目目标 |

**给本项目的建议**：验收期优先用**免费 Apple ID + Sideloadly**（零成本）；若用户愿意 $99/年则用 **TestFlight**（避免 7 天重签）。具体账号决策留到后期，不阻塞当前研究。

---

## 5. KXBuild 的定位（可研究，非强制依赖）

按用户决定，KXBuild 从"主路径"降级为**可选研究对象**：

- ✅ 事实（已核实）：真实开源项目（GitHub `kxbuild/kxbuild`，官网 kxbuild.net，2022 至今），可在 Windows/Linux 原生编译 Swift/SwiftUI/UIKit、签名、出 .ipa、USB 真机调试，xcodebuild 兼容。
- ⚠️ 但：**第三方工具、商业许可、非 Apple 官方**；无 iOS 模拟器；官方文档未明确列出 SpriteKit 与 iPad 目标；网络可达但本机未安装。
- **决定**：不作为项目强制依赖。可在后期作为"如果借 Mac 不便时的备选"做有限研究，但项目的代码结构、构建脚本、文档都必须以**标准 Xcode/Mac 路径**为准，确保随时可切回官方工具链。
- **不采取的行动**：现在不安装、不将其纳入构建流程、不基于它做架构决策。

---

## 6. 备选交付路径（供后期参考，非当前决策）

| 路径 | 做法 | 是否需 Mac | 评价 |
|---|---|---|---|
| **A 借 Mac + Xcode（主路径）** | 后期借 Mac，标准 Xcode 工程出 .ipa | 需（后期借） | 稳健、官方、可复现；用户已确认可借 |
| B 云 Mac / CI | 推 Git → GitHub Actions macOS runner / Codemagic 编译签名 | 需云端 Mac | 成熟，但持续成本 + 非本地；备选 |
| C KXBuild（可选研究） | Windows 原生编译出 .ipa | 否 | 第三方、未验证充分；**不强制依赖** |
| D Swift Playgrounds（已否定） | iPad 参与编译 | iPad 参与 | 违反"iPad 仅验收"，已废弃 |
| E 跨平台框架 | Flutter/Unity/RN | 最终仍需 macOS | 不能省 Mac，只是推迟 |
| F 自购 Mac mini | 常驻构建机 | 需购买 | 用户明确"现在无需购买"，非当前选项 |

**结论**：主路径 A；B/C 仅为后期备选，不影响当前架构决策。

---

## 7. 明确不做 / 不声称

- 不把 Windows 桌面测试版当 iPad 版本交付。
- 不声称"Windows 编译成功 = iPad 已验证"。
- 不采用黑苹果 / 破解虚拟机 / 来路不明的 Xcode Windows 版。
- 不强行采用未经验证的第三方编译工具作为项目依赖。
- 不在本阶段安装工具链、不开发游戏代码、不进入 Phase 1——等用户批准。
- 从第一天起避免任何"只能在 KXBuild 下工作、Mac 上打不开"的私有工程结构。

---

## 8. 待用户决策（提交报告后批复，均不阻塞当前研究）

| 编号 | 决策 | 说明 |
|---|---|---|
| D8 | 分发方式：免费 Apple ID + Sideloadly（7 天重签）vs $99/年 TestFlight | 留到后期，不阻塞 |
| D11 | 渲染方案：说明书指定 SpriteKit，是否坚持？考虑到 Mac 最终构建 + Windows 日常开发，SpriteKit 在 Mac Xcode 下完全可用；Windows 侧只做逻辑单测不做渲染验证 | 建议保持 SpriteKit（Xcode 官方支持），Windows 不验证渲染 |
| D12 | 确认"借来的 Mac"的大致时间/渠道，以便规划最终构建阶段 | 后期确认即可 |

> 注：上一版的 D5/D6/D7/D9/D10（围绕 KXBuild 强制依赖与 Windows 本地出 IPA）因本次决定**已作废**，不再需要批复。

---

## 9. 相关文档

- TECHNICAL_FEASIBILITY.md（技术结论，部分被本版更新）
- WINDOWS_ENVIRONMENT.md（环境实测）
- RISK_REGISTER.md（已按本决定调整交付链风险）
- DEVELOPMENT_ROADMAP.md（已按本决定调整）

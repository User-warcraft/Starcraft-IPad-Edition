# WINDOWS_ENVIRONMENT.md — Windows 开发环境实测报告

> ⚠️ **历史文档 · 环境已变化（2026-12-26 独立验收整改时标注）**
> 本文写于"环境无任何 Swift 编译器"时期。用户随后安装了官方 Swift 6.4.3，Windows 现已是完整的 Swift 开发/测试环境（见 `BUILD_INSTRUCTIONS.md`）。本文第 1 节"用户只有 iPad + Swift Playgrounds、没有 Mac"的表述已过时：iPad 仅用于最终验收，构建走 Mac Xcode。保留本文仅为记录环境决策依据。

> 文档版本：v0.1（Phase 0）
> 生成日期：2026-12-13
> 状态：**已实测**（本报告的数据来自本次运行环境中的真实命令输出，非推测）

## 1. 目的

本项目用户只有 iPad + Swift Playgrounds，没有 Mac / Xcode。Windows 虚拟机是**开发、测试与调试**环境（说明书 2.1、2.3）。本文档记录该环境的真实能力边界，作为技术可行性结论和后续工具选型的依据。

## 2. 实测硬件与系统

| 项目 | 实测值 | 获取方式 |
|---|---|---|
| 操作系统 | Microsoft Windows 10 专业版，Build 19045 | `Win32_OperatingSystem` |
| CPU | Intel Core i5-8259U @ 2.30 GHz | `Win32_Processor` |
| 逻辑处理器 | 8 | `NUMBER_OF_PROCESSORS` |
| 物理内存 | 15.87 GB（总量） | `TotalVisibleMemorySize` |
| 可用内存（测量时） | **2.91 GB** | `FreePhysicalMemory` |
| C 盘可用空间 | 103.86 GB / 931.01 GB | `Win32_LogicalDisk` |

**解读：**
- CPU 为 2018 年的低功耗移动级四核八线程，可承担 SDL3 测试端的 2D 渲染与中等规模模拟，但**不能把 500 单位压力测试的帧率当作 iPad 性能结论**。
- 测量时可用内存仅 2.91 GB（总量 15.87 GB 已被占用）。这是**瞬时快照**，不代表长期可用量；大规模测试前应关闭无关程序并重新测量。Windows 测试端应控制内存占用，避免用大地图 + 数千单位把虚拟机swap 拖垮。
- 磁盘空间充足，足以存放工具链、数据与测试资产。

## 3. 实测工具链（关键结论）

| 工具 | 检测结果 | 判定 |
|---|---|---|
| Python | `Python 3.13.14` | ✅ **已安装**，可用于测试、数据转换、开发辅助（说明书 2.3） |
| Git | `git version 2.55.0.windows.3` | ✅ **已安装**，可用于版本管理 |
| Swift（`swift --version`） | `command not found` | ❌ **未安装** |
| clang | `command not found` | ❌ **未安装** |
| gcc | `command not found` | ❌ **未安装** |
| SDL3 | 无头文件 / 无库 / 无 pkg-config 条目 | ❌ **未安装** |

## 4. 由实测得出的硬约束

1. **Windows 端当前无法编译任何 Swift 代码。** 说明书 2.3 建议"Windows 版本用 Swift 共享游戏核心"——这一建议在**当前环境下不可执行**。要么：(a) 在 Windows 上安装 Swift 工具链并验证其与 SDL3 的集成；要么 (b) 改用另一种跨平台核心语言，把 Swift 仅作为 iPad 端上层。此事必须在 Phase 1 前决策（见 RISK_REGISTER.md R-01、DEVELOPMENT_ROADMAP.md 决策点 D1）。
2. **C/C++ 本地工具链完全缺失。** 若选择 SDL3 + C/C++ 路线，需先安装编译器与 SDL3 开发库；本环境是干净的 Windows 10，无 MSYS2/MinGW/Visual Studio Build Tools 证据。
3. **iPad 端无法在 Windows 上编译或验证。** 说明书 1.2 第 10 条"不允许把桌面模拟器成功运行当成 iPad 版本已经成功"——本环境**根本不具备**运行 SpriteKit / SwiftUI / iOS SDK 的能力，此项必须诚实标记，**iPad 端所有验收都必须在用户自己的 iPad 上完成**。
4. **可立即开展的工作**：纯数据定义（JSON/CSV）、规则文档、单元测试逻辑（Python 原型）、地图格式解析研究、素材占位规划——这些不依赖缺失的编译器。

## 5. 待用户在 Windows 环境确认/操作的事项

- [ ] 确认是否允许在本虚拟机安装 Swift for Windows、MinGW/MSYS2、SDL3 开发库（涉及软件安装与磁盘写入）。
- [ ] 确认 Python 3.13 是否可作为测试与数据工具的正式基线版本。
- [ ] 确认 Git 仓库初始化位置与远端（当前工作区 `C:\WorkBuddy\Starcraft IPad Edition` 为空目录）。

## 6. 说明与限制

- 本报告是**某一时刻的快照**。软件安装、系统更新后需重新实测并更新版本。
- 未安装 ≠ 不可安装。本报告的职责是如实记录现状，不臆断安装的可行性或耗时。
- 查询 Swift/编译器/SDL3 的方式为 PATH 中的命令查找 + 文件系统检查；不排除存在未加入 PATH 的绿色版工具。若用户知道某工具的实际路径，请提供以便重新核验。

## 7. 相关文档

- TECHNICAL_FEASIBILITY.md — 基于本环境的技术路线结论
- RISK_REGISTER.md — R-01（工具链缺失）、R-02（iPad 无法本地验收）

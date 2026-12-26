# ANIMATION_ENUM_FIX_REPORT.md — GitHub Actions Swift 编译错误修复报告

> 日期：2026-12-26
> 触发错误：`Platforms/iPadApp/StarCraftPad/Sources/GameScene.swift:266` — `type 'AnimationKind' has no member 'attackMarker'`
> 范围：仅修正 iPad 表现层渲染器 `GameScene.swift` 的枚举成员误用；未修改 SharedCore、游戏机制、测试预期或 v0.8.1 冻结基线。

## 1. 根因判断

全工程符号检索结果：

| 符号 | 定义位置 | 引用情况 |
|---|---|---|
| `AnimationKind.attackFlash` | `Platforms/SharedPresentation/Sources/SharedPresentation/AudioCue.swift:55`（8 个成员） | `GameScene.swift:267` 动画色表 |
| `RenderOverlay.Kind.attackMarker` | `Platforms/SharedPresentation/Sources/SharedPresentation/PresentationSnapshot.swift:57-63`（5 个成员） | `GameScene.swift` 覆盖层渲染循环 |

`GameScene.swift:266` 原式 `case .attackFlash, .attackMarker: return .red` 位于 `animationColor(_ kind: AnimationKind)` 中，把 **`RenderOverlay.Kind` 的成员误写进了 `AnimationKind` 的穷尽 switch**，因此 Swift 报 `AnimationKind has no member 'attackMarker'`。

结论：**`attackMarker` 不是遗漏的 `AnimationKind` 成员，而是 `GameScene.swift` 使用了错误的成员名称/渲染位置**。若向 `AnimationKind` 添加该成员，会造成动画时间轴中出现永远不会被 push 的伪成员，反而污染数据模型；正确做法是把红色攻击标记着色归位到覆盖层渲染分支。

## 2. 修改文件与原因

仅修改 1 个文件：`Platforms/iPadApp/StarCraftPad/Sources/GameScene.swift`

1. `animationColor(_:)`：`case .attackFlash, .attackMarker: return .red` → `case .attackFlash: return .red`
   - 移除不属于 `AnimationKind` 的误用成员，保持 switch 对 8 个成员穷尽。
2. 覆盖层渲染循环（`render(snapshot:)` 第 107–128 行）：新增
   ```swift
   // 原版 SC1 惯例：攻击标记始终为红色；其余覆盖层有效青色/无效红色。
   let isAttack = overlay.kind == .attackMarker
   let color: SKColor = isAttack ? .red : (overlay.valid ? .cyan : .red)
   ```
   并让矩形与圆形标记的 `strokeColor` / `fillColor` 使用该 `color`。
   - 保证「攻击标记红色」的原有意图不被删除：原先 `overlay.valid ? .cyan : .red` 会让有效攻击标记显示青色；归位后 `.attackMarker` 始终红色，其余覆盖层行为完全不变。

## 3. 同类枚举成员一致性排查

对 iPad 层全部 `switch` 分支与 SharedPresentation/SharedCore 枚举定义逐一核对：

| 枚举 | 定义成员数 | iPad 层分支一致性 |
|---|---|---|
| `AnimationKind` | 8 | ✅ 修复后 8/8 穷尽，无错用成员 |
| `AudioCue` | 14 | ✅ `AudioEngine` 频率/声像/时长 switch 全覆盖 |
| `MenuScreen` | 8 | ✅ `ContentView` 全覆盖 |
| `TargetingMode` | 4 | ✅ `ContentView` 含 `default` |
| `TerrainType` | 5 | ✅ `GameScene` 全覆盖 |
| `FogVisibility` | 3 | ✅ `GameScene` 全覆盖 |
| `RenderOverlay.Kind` | 5 | ✅ 使用 `== .attackMarker` 精确判定，无误用 |

未发现其他枚举成员不一致问题。

## 4. 验证结果（Windows 实测）

| 项目 | 结果 |
|---|---|
| SharedCore 全量测试 | **159 tests, 0 failures**（`BuildReports/test_fix_animation_sharedcore.log`，零编译警告；首轮 DLL 锁由脚本隔离目录回退） |
| SharedPresentation 全量测试 | **16 tests, 0 failures**（`BuildReports/test_fix_animation_presentation.log`，零编译警告） |
| 结构/Mac 就绪校验 | **412 checks, 0 errors**（`BuildReports/structure_check_animation_fix.log`） |
| `AnimationKind` 静态穷尽性 | 定义 8 项 / 分支 8 项，缺失 0，多余 0；`animationColor` 内无 `attackMarker` |

**诚实边界**：Windows 无法编译 SwiftUI/SpriteKit 层，本修复的编译正确性依据为符号定义比对 + 静态穷尽性检查；**GitHub Actions / Mac 真实编译尚未执行**，需推送后由 CI 验证。

## 5. 交付状态

- 已完成：定位、最小修复、全量测试、同类枚举排查、本报告。
- **未提交、未推送 GitHub**，等待用户验收。
- 提醒：当前本地 `main`（`1f9c525`）与 `origin/main`（`dd9946a`）已分叉，推送前需先合并/变基，以同时带上此前的 Xcode 路径修复与本轮动画枚举修复。

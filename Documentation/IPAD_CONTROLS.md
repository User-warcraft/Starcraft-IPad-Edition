# IPAD_CONTROLS.md — iPad 界面与触控方案

> ⚠️ **历史文档 · 路线已变更（2026-12-26 独立验收整改时标注）**
> 本文写于 Swift Playgrounds (.swiftpm) 路线时期；该路线已废弃，现行为标准 **Xcode 工程**（`Platforms/iPadApp/StarCraftPad.xcodeproj`）。文中关于 Playgrounds 资源限制、无 Info.plist、无法锁横屏的讨论不再适用（横屏由显式 `Info.plist` 控制）。触控手势设计原则仍有效，实际实现见 `PHASE7_ARCHITECTURE.md` 与 `Platforms/SharedPresentation/TouchInput.swift`。

> 文档版本：v0.1（Phase 0）
> 生成日期：2026-12-13
> 状态：**方案已设计，关键项待 iPad 实测**
> 依据：说明书 9.1~9.4 界面/触控/横屏、第二章平台约束

## 1. 平台技术选型

| 层 | 技术 | 理由 |
|---|---|---|
| 菜单/设置/部分 HUD | SwiftUI | 说明书 2.2 指定；声明式 UI 适合非实时界面 |
| 2D 游戏画面 | SpriteKit | 说明书 2.2 指定；适合 RTS 俯视 2D 渲染 |
| 触控手势 | SwiftUI Gesture + SpriteKit 节点事件 | 原生手势识别，减少自研触摸判定的误差 |
| 数据/存档 | Foundation | 说明书 2.2 |
| 音效/音乐 | AVFoundation | 前台播放；无后台模式（见 ASSET_PIPELINE.md 6） |
| Metal | 可选，Phase 8 后 | 说明书 2.2"后期可选" |

全部在 Swift Playgrounds 的 `.swiftpm` 工程内实现，不使用 storyboard / Interface Builder（Playgrounds 不支持，见 TECHNICAL_FEASIBILITY.md 2.1）。

## 2. 主界面（说明书 9.1）

菜单结构：主菜单 → 单人游戏 / 自定义游戏 / 加载游戏 / 设置 / 版本信息；游戏内 → 暂停 / 退出。
- 用 SwiftUI 实现菜单栈，避免自研页面管理。
- 设置项：音量、画面、操作、AI 难度、地图选择记录（说明书 12）。

## 3. 游戏 HUD（说明书 9.2）

常驻元素：矿物、瓦斯、人口、当前选择单位/建筑信息、生产队列、命令按钮、小地图、游戏时间、消息提示。
- HUD 用 SwiftUI 覆盖在 SpriteKit 场景之上（`UIHostingController` 或在 SwiftUI 中嵌入 `SpriteView`），让菜单与 HUD 复用同一套样式。
- 横屏下 HUD 占据边缘，中央留给地图；避免遮挡（说明书 9.4）。

## 4. 触控操作映射（说明书 9.3）

| 操作 | 手势 | 实现要点 |
|---|---|---|
| 单击选择 | Tap | 命中测试（SpriteKit 节点 / 格子坐标） |
| 拖动框选 | Drag（地图空白起点） | 画框选矩形，选中范围内己方单位 |
| 双击选同类 | Double Tap | 视野内同类型单位批量选中 |
| 点击移动/攻击/建筑 | Tap（目标） | 根据目标与命令模式派发 command |
| 长按 | Long Press | 呼出上下文菜单/技能轮盘 |
| 拖动地图 | Pan（双指或边缘拖） | 平移镜头，边界钳制 |
| 双指缩放 | Pinch | 缩放镜头，限制缩放范围 |
| 多单位编队 | 触控面板 + 数字键位（屏幕按钮） | 用 HUD 编队按钮，避免依赖物理键盘 |
| 技能释放 | 长按技能按钮 + 点击目标 | 目标选择模式（射程内高亮） |
| 建造位置选择 | 点击建造命令 + 地图落点 | 显示可放置/不可放置反馈 |

**原则**：说明书 9.3 要求"提供触控操作设置，避免过度依赖键盘"——所有 RTS 操作必须有纯触控路径；物理键盘仅作可选增强。

## 5. 横屏问题（最高优先级实测项）

**冲突点**：说明书 9.4 要求横屏；但 Swift Playgrounds 无 Info.plist，社区多帖（截至 2025-12）反馈无法强制锁定方向（见 TECHNICAL_FEASIBILITY.md 2.1）。

**必须在用户 iPad 上实测的候选方案（按优先级）：**
1. 检查当前 Playgrounds 版本的 capabilities 编辑器是否提供"Supported Interface Orientations"或等价项（thread 728134 提到 capabilities 编辑器）。
2. 若可编辑 `.swiftpm` 的 `Package.swift`/资源，尝试注入 `UISupportedInterfaceOrientations`（thread 704441 的思路）——需在 iPad 上确认可行路径。
3. 若以上不可行：在 SwiftUI 根视图检测设备方向，竖屏时显示"请横屏使用"全屏提示，旋转后进入游戏（thread 704543 提及的社区做法）。这是**降级方案**，但能保证不出现错乱界面，符合说明书 9.4"避免 HUD 遮挡"的精神。

**判定标准**：必须在用户 iPad 上看到横屏锁定或满意的竖屏提示后，才能认为此项通过；在此之前标为【待实测】。

## 6. 性能相关（对接说明书第十三章）

- HUD 与游戏画面分离渲染，HUD 更新频率可低于游戏帧率（如资源数字每秒刷新数次而非每帧）。
- 双指缩放设定缩放级别上限/下限，避免极端缩放下的重绘开销。
- 帧率、模拟耗时等调试信息以可开关的 Debug HUD 显示（Phase 1 要求 FPS 显示）。

## 7. Phase 1 触控最小集（供 Phase 1 实施参考，非本阶段实现）

横屏窗口 → 单击选择 → 拖动框选 → 点击移动 → 镜头拖动/缩放 → 基础攻击指令。其余（编队、技能、建造位置）按 Phase 3/7 推进。

## 8. 相关文档

- TECHNICAL_FEASIBILITY.md（横屏/能力边界）
- ASSET_PIPELINE.md（资源加载限制与占位策略）
- RISK_REGISTER.md（R-03 横屏风险）

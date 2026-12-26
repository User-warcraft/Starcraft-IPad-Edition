# PHASE7_ARCHITECTURE.md — Phase 7 完整 iPad 体验架构

> 文档版本：v1.0（2026-12-25）
> 依据：说明书 9.1~9.4、12、14 章；`IPAD_CONTROLS.md`、`ENGINE_ARCHITECTURE.md`
> 核心原则：**唯一正式游戏核心 = Swift SharedCore**；表现层只读取状态，绝不写回核心模拟。

## 1. 分层与数据流

```
SharedCore (GameState, Simulation, ContentCatalog, CampaignRunner, SaveSystem)
   │  只读
   ▼
SharedPresentation (Windows 可编译、XCTest 实测)
   ├── GameSessionController   会话/菜单/战役或遭遇战/存档/渲染循环
   ├── SnapshotBuilder         GameState → PresentationSnapshot（迷雾/可见性/小地图）
   ├── HUDViewModel            资源/选择/命令/队列/目标/告警/调试
   ├── CameraState             视口/缩放/锚点缩放/边界钳制/坐标互转
   ├── SelectionResolver       命中测试/框选/双击同类（含建筑占地）
   ├── TouchGestureRouter      纯确定性手势状态机（Tap/框选/双击/长按/双指 Pan+Pinch）
   ├── CommandRouter           命令意图 → SharedCore 正式命令 + 回执/音效
   ├── AudioCueBus             音效事件去抖限流
   ├── AnimationTimeline       确定性 tick 动画事件表
   └── GameSettings            音量/画面/操作/AI 难度/记录，含容错持久化
   │  SwiftUI / SpriteKit 消费
   ▼
Platforms/iPadApp/StarCraftPad
   ├── GameHost                @MainActor ObservableObject + CADisplayLink 固定步长驱动
   ├── MapCanvasView           UIViewRepresentable + SKView + UITouch 事件桥
   ├── GameScene               SceneRendering 的 SpriteKit 实现（地形/迷雾/单位/动画缓存）
   ├── ContentView             菜单栈 + HUD + 小地图 Canvas + 设置/存档 UI
   ├── AudioEngine             AVFoundation 内存生成 PCM 音效（零外部素材版权风险）
   └── RenderProtocol.swift    平台层边界契约（只读 PresentationSnapshot）
```

## 2. 关键设计决策

1. **表现层平台无关**：`SharedPresentation` 仅依赖 Foundation + SharedCore，在 Windows Swift 6.4.3 编译并 XCTest 实测；iPadOS 直接复用同一套代码，避免"Windows 一套、iPad 另一套"的逻辑漂移。
2. **确定性手势**：`TouchGestureRouter` 不读系统时钟，时间由 `advanceClock(seconds)` 显式注入；相同事件序列与时间间隔必得相同 `TouchIntent` 序列，纳入自动化测试。
3. **纯触控命令路径**：所有 RTS 操作均有 HUD 触控路径（选择/框选/双击/长按/编队/建造落点/技能目标/装载/停止/加选），键盘非必需，符合说明书 9.3。
4. **迷雾与可见性一致**：`SnapshotBuilder` 直接调用 `FogOfWarSystem.isPositionVisible/isPositionExplored/isEntityVisible`，HUD 与小地图消费同一份快照，杜绝"迷雾外泄露单位"。
5. **HUD 前置条件真实反映核心**：`HUDViewModel` 按 `techState` 与资源/人口判断按钮可用性与禁用原因，避免"按钮可点但命令被拒"。
6. **音效无版权风险**：`AudioEngine` 按 `AudioCue` 生成不同频率/包络的 PCM WAV 短音，无外部素材依赖；前台播放，无后台模式。
7. **Xcode 工程完整性**：`StarCraftPad.xcodeproj` 引用本地 `../../../SharedCore` 与 `../../SharedPresentation`，并把 `../../../Data` 打包为 App Resources（相对 `.xcodeproj` 目录）；横屏由 `Info.plist` 的 `UISupportedInterfaceOrientations~ipad` 声明。

## 3. Windows 实测与 Apple 构建边界

- Windows 实测通过：SharedCore 151 tests + SharedPresentation 15 tests；FrameExporter 直接驱动真实核心导出帧快照，生成 `PHASE7_VISUAL_PREVIEW.html` 供可视化验收。
- Apple 平台（SpriteKit / SwiftUI / AVFoundation / UIKit）源码在 Windows 上无法编译；已在工程结构、协议与符号层面做静态校验。**真实 iPad 编译与触控/横屏实测仍待借 Mac 完成（R-17）**，不宣称已通过。

## 4. 新增核心门面（Phase 7）

- `Simulation.configureEconomy(playerID:resources:supplyCap:)`：自定义遭遇战开局经济布置。
- `Simulation.issueStop(entityID:)`：清除移动/攻击/采集指令的停止命令。

## 5. 相关文档

- `PHASE7_COMPLETION_REPORT.md`、`PHASE7_VISUAL_PREVIEW.html`
- `IPAD_CONTROLS.md`、`BUILD_INSTRUCTIONS.md`、`RISK_REGISTER.md`

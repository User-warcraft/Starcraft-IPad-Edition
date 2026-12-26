import Foundation
import SharedPresentation

/// 平台层与核心层的边界契约（Phase 7 完整实现）。
///
/// 设计原则：
/// - SharedCore 只产出 GameState；SharedPresentation 派生 PresentationSnapshot。
/// - SpriteKit 渲染器（GameScene）遵守 SceneRendering，只读快照，绝不写回核心状态。
/// - 本文件不 import SpriteKit，仅定义协议；具体实现见 Sources/GameScene.swift。
protocol SceneRendering: AnyObject {
    func render(snapshot: PresentationSnapshot)
}

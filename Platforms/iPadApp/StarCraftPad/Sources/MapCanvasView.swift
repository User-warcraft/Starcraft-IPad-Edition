import SwiftUI
import UIKit
import SpriteKit
import SharedPresentation

/// SwiftUI 容器：承载 SKView 与纯触控输入桥。
/// 手势映射遵循 IPAD_CONTROLS.md 第 4 节：单指选择/框选、双击同类、长按上下文、双指平移/缩放。
struct MapCanvasView: UIViewRepresentable {
    @ObservedObject var host: GameHost

    func makeCoordinator() -> Coordinator {
        Coordinator(host: host)
    }

    func makeUIView(context: Context) -> TouchBridgeView {
        let view = TouchBridgeView()
        view.isMultipleTouchEnabled = true
        view.backgroundColor = .black
        view.host = host
        view.scene = GameScene()
        let skView = SKView(frame: UIScreen.main.bounds)
        skView.ignoresSiblingOrder = true
        skView.showsFPS = false
        skView.showsNodeCount = false
        view.skView = skView
        view.addSubview(skView)
        let longPress = UILongPressGestureRecognizer(target: context.coordinator,
                                                     action: #selector(Coordinator.longPress(_:)))
        longPress.minimumPressDuration = 0.55
        longPress.allowableMovement = 12
        view.addGestureRecognizer(longPress)
        if let scene = view.scene {
            skView.presentScene(scene)
        }
        return view
    }

    func updateUIView(_ uiView: TouchBridgeView, context: Context) {
        guard let snapshot = host.snapshot, let scene = uiView.scene else { return }
        scene.size = CGSize(width: snapshot.camera.viewportWidth,
                            height: snapshot.camera.viewportHeight)
        uiView.skView?.frame = uiView.bounds
        scene.render(snapshot: snapshot)
    }

    final class Coordinator: NSObject {
        let host: GameHost
        init(host: GameHost) { self.host = host }

        /// UIKit 手势动作在主线程派发；显式 MainActor 隔离以同步调用 @MainActor 的 GameHost.handleTouch。
        @MainActor @objc func longPress(_ recognizer: UILongPressGestureRecognizer) {
            guard recognizer.state == .began, let view = recognizer.view else { return }
            let p = recognizer.location(in: view)
            host.handleTouch([.longPressRecognized(at: ScreenPoint(x: p.x, y: p.y))])
        }
    }
}

/// UIView 桥：把原始 UITouch 序列翻译成 RawTouchEvent，交给 TouchGestureRouter 确定性处理。
final class TouchBridgeView: UIView {
    weak var host: GameHost?
    weak var skView: SKView?
    var scene: GameScene?
    private var touchIDs: [UITouch: Int] = [:]
    private var nextTouchID: Int = 1

    private func point(of touch: UITouch) -> ScreenPoint {
        let p = touch.location(in: self)
        return ScreenPoint(x: p.x, y: p.y)
    }

    private func id(of touch: UITouch) -> Int {
        if let existing = touchIDs[touch] { return existing }
        let assigned = nextTouchID
        nextTouchID += 1
        touchIDs[touch] = assigned
        return assigned
    }

    /// Set<UITouch> 遍历顺序不确定；按已分配的触控 ID 升序排列，保证多指事件顺序确定。
    private func sortedTouches(_ touches: Set<UITouch>) -> [UITouch] {
        touches.map { ($0, id(of: $0)) }.sorted { $0.1 < $1.1 }.map { $0.0 }
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        let events = sortedTouches(touches).map { RawTouchEvent.fingerDown(id: id(of: $0), at: point(of: $0)) }
        host?.handleTouch(events)
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        let events = sortedTouches(touches).map { RawTouchEvent.fingerMove(id: id(of: $0), to: point(of: $0)) }
        host?.handleTouch(events)
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        let events = sortedTouches(touches).map { RawTouchEvent.fingerUp(id: id(of: $0), at: point(of: $0)) }
        for touch in touches { touchIDs.removeValue(forKey: touch) }
        host?.handleTouch(events)
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        for touch in touches { touchIDs.removeValue(forKey: touch) }
        host?.handleTouch([.fingersCancelled])
    }
}

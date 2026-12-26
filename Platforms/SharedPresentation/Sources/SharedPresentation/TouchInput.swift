import Foundation
import SharedCore

/// 触控意图：全部 RTS 操作均有纯触控路径（说明书 9.3）。
public enum TouchIntent: Equatable, Sendable {
    case selectAt(ScreenPoint, additive: Bool)
    case boxSelect(ScreenRect, additive: Bool)
    case doubleTap(ScreenPoint)
    case longPress(ScreenPoint)
    case pan(dx: Double, dy: Double)
    case zoom(factor: Double, anchor: ScreenPoint)
    case command(CommandIntent)
    case controlGroup(slot: Int, assign: Bool)
    case cancel
}

public enum CommandIntent: Equatable, Sendable {
    case move(to: GridPosition)
    case attack(targetID: EntityID)
    case gather(nodeID: UInt64)
    case build(typeKey: String, at: GridPosition)
    case train(typeKey: String, buildingID: EntityID)
    case research(upgradeKey: String, buildingID: EntityID)
    case cast(abilityKey: String, targetID: EntityID?, at: GridPosition?)
    case load(transportID: EntityID, passengerID: EntityID)
    case unload(transportID: EntityID, at: GridPosition?)
    case stop
}

public enum CommandRejection: String, Codable, Equatable, Sendable {
    case noSelection
    case notOwned
    case unknownEntity
    case unknownType
    case mapOutOfBounds
    case engineRejected
    case pendingTargetRequired
}

public struct CommandOutcome: Equatable, Sendable {
    public let accepted: Bool
    public let rejection: CommandRejection?
    public let detail: String?
    public let cues: [AudioCue]

    public init(accepted: Bool, rejection: CommandRejection? = nil,
                detail: String? = nil, cues: [AudioCue] = []) {
        self.accepted = accepted
        self.rejection = rejection
        self.detail = detail
        self.cues = cues
    }

    public static let success = CommandOutcome(accepted: true, cues: [.commandAck])
    public static func rejected(_ reason: CommandRejection, detail: String? = nil) -> CommandOutcome {
        CommandOutcome(accepted: false, rejection: reason, detail: detail, cues: [.invalidAction])
    }
}

/// 原始触控事件（平台层把 UIKit / SwiftUI Gesture 事件翻译为本结构）。
public enum RawTouchEvent: Equatable, Sendable {
    case fingerDown(id: Int, at: ScreenPoint)
    case fingerMove(id: Int, to: ScreenPoint)
    case fingerUp(id: Int, at: ScreenPoint)
    case fingersCancelled
    /// 由平台长按手势识别器在达到阈值后触发。
    case longPressRecognized(at: ScreenPoint)
    /// 直接注入命令（HUD 按钮 / 编队面板）。
    case command(CommandIntent)
    case controlGroup(slot: Int, assign: Bool)
    case cancel
}

/// 触控手势参数（可在设置中调节）。
public struct TouchGestureConfiguration: Codable, Equatable, Sendable {
    /// 单指移动超过该距离视为框选拖拽（点）而非单击。
    public var tapSlopPoints: Double
    /// 双击最大间隔（秒）。
    public var doubleTapInterval: Double
    /// 双击最大位移（点）。
    public var doubleTapSlopPoints: Double

    public init(tapSlopPoints: Double = 10.0,
                doubleTapInterval: Double = 0.32,
                doubleTapSlopPoints: Double = 18.0) {
        self.tapSlopPoints = tapSlopPoints
        self.doubleTapInterval = doubleTapInterval
        self.doubleTapSlopPoints = doubleTapSlopPoints
    }
}

/// 纯确定性手势状态机：相同事件序列 + 相同 elapsedSeconds 必得相同意图序列。
/// 单指：Tap / 拖拽框选 / 双击 / 长按；双指：Pan + Pinch。
public final class TouchGestureRouter {
    public let configuration: TouchGestureConfiguration
    private var active: [Int: ScreenPoint] = [:]
    private var startPoint: ScreenPoint?
    private var dragging: Bool = false
    /// HUD「加选」开关状态（触控端的 Shift 等价路径）。
    public private(set) var additiveSelectionEnabled: Bool = false
    private var lastTapPoint: ScreenPoint?
    private var lastTapTime: Double = -1_000_000
    private var clock: Double = 0
    private var lastPinchDistance: Double?
    private var lastTwoFingerCenter: ScreenPoint?

    public init(configuration: TouchGestureConfiguration = TouchGestureConfiguration()) {
        self.configuration = configuration
    }

    public func advanceClock(_ seconds: Double) {
        guard seconds.isFinite, seconds > 0 else { return }
        clock += seconds
    }

    /// HUD「加选」开关（触控端的 Shift 等价路径）。
    public func setAdditiveSelection(_ enabled: Bool) {
        additiveSelectionEnabled = enabled
    }

    public func reset() {
        active.removeAll()
        startPoint = nil
        dragging = false
        additiveSelectionEnabled = false
        lastTapPoint = nil
        lastTapTime = -1_000_000
        lastPinchDistance = nil
        lastTwoFingerCenter = nil
    }

    /// 处理一批原始触控事件，返回确定的意图列表。
    public func handle(_ events: [RawTouchEvent]) -> [TouchIntent] {
        var out: [TouchIntent] = []
        for event in events {
            switch event {
            case .fingerDown(let id, let point):
                if active.isEmpty {
                    startPoint = point
                    dragging = false
                    active[id] = point
                } else if active.count == 1 {
                    // 第二指落下：取消单指框选，进入双指 Pan/Pinch。
                    dragging = false
                    startPoint = nil
                    active[id] = point
                    updateTwoFingerBaseline()
                } else {
                    active[id] = point
                    updateTwoFingerBaseline()
                }

            case .fingerMove(let id, let point):
                guard let previous = active[id] else { continue }
                active[id] = point
                if active.count >= 2 {
                    let center = twoFingerCenter()
                    let distance = twoFingerDistance()
                    if let oldCenter = lastTwoFingerCenter, let oldDistance = lastPinchDistance {
                        out.append(.pan(dx: center.x - oldCenter.x,
                                        dy: center.y - oldCenter.y))
                        if oldDistance > 1.0 {
                            out.append(.zoom(factor: distance / oldDistance, anchor: center))
                        }
                    }
                    lastTwoFingerCenter = center
                    lastPinchDistance = distance
                } else if let start = startPoint {
                    if !dragging &&
                        (point.offset(dx: -start.x, dy: -start.y)).magnitude > configuration.tapSlopPoints {
                        dragging = true
                    }
                    _ = previous
                }

            case .fingerUp(let id, let point):
                let wasMulti = active.count >= 2
                active.removeValue(forKey: id)
                if wasMulti {
                    if active.count < 2 {
                        lastTwoFingerCenter = nil
                        lastPinchDistance = nil
                    }
                    continue
                }
                guard let start = startPoint else { continue }
                if dragging {
                    out.append(.boxSelect(ScreenRect.between(start, point), additive: additiveSelectionEnabled))
                } else {
                    let isDouble: Bool
                    if let last = lastTapPoint,
                       clock - lastTapTime <= configuration.doubleTapInterval,
                       (point.offset(dx: -last.x, dy: -last.y)).magnitude <= configuration.doubleTapSlopPoints {
                        isDouble = true
                        lastTapPoint = nil
                    } else {
                        isDouble = false
                        lastTapPoint = point
                        lastTapTime = clock
                    }
                    if isDouble {
                        out.append(.doubleTap(point))
                    } else {
                        out.append(.selectAt(point, additive: additiveSelectionEnabled))
                    }
                }
                startPoint = nil
                dragging = false

            case .fingersCancelled:
                reset()

            case .longPressRecognized(let point):
                // 长按只在单指静止时生效。
                if active.count == 1 && !dragging {
                    active.removeAll()
                    startPoint = nil
                    out.append(.longPress(point))
                }

            case .command(let intent):
                out.append(.command(intent))

            case .controlGroup(let slot, let assign):
                out.append(.controlGroup(slot: slot, assign: assign))

            case .cancel:
                out.append(.cancel)
            }
        }
        return out
    }

    private func twoFingerCenter() -> ScreenPoint {
        let pts = Array(active.values.prefix(2))
        guard pts.count == 2 else { return .init(x: 0, y: 0) }
        return ScreenPoint(x: (pts[0].x + pts[1].x) / 2.0,
                           y: (pts[0].y + pts[1].y) / 2.0)
    }

    private func twoFingerDistance() -> Double {
        let pts = Array(active.values.prefix(2))
        guard pts.count == 2 else { return 0 }
        let dx = pts[0].x - pts[1].x
        let dy = pts[0].y - pts[1].y
        return (dx * dx + dy * dy).squareRoot()
    }

    private func updateTwoFingerBaseline() {
        lastTwoFingerCenter = active.count >= 2 ? twoFingerCenter() : nil
        lastPinchDistance = active.count >= 2 ? twoFingerDistance() : nil
    }
}

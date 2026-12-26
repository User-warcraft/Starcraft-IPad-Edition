import Foundation
import SharedCore

/// 音效提示事件（平台层映射到 AVFoundation 播放；核心层不感知音效）。
public enum AudioCue: String, Codable, Equatable, Sendable, CaseIterable {
    case uiTap
    case select
    case commandAck
    case move
    case attack
    case gather
    case buildStart
    case buildComplete
    case trainComplete
    case ability
    case alert
    case invalidAction
    case victory
    case defeat
}

/// 音效提示总线：按帧去抖并限流，避免同 tick 大量重复触发。
public struct AudioCueBus: Codable, Equatable, Sendable {
    public var pending: [AudioCue]
    private var lastEmitted: [AudioCue: UInt64]

    public init() {
        pending = []
        lastEmitted = [:]
    }

    /// 按 cue 去重（保持首次出现顺序）并合并到待播放队列。
    public mutating func enqueue(_ cues: [AudioCue], atTick tick: UInt64,
                                 cooldownTicks: UInt64 = 3) {
        for cue in cues {
            if let last = lastEmitted[cue], tick < last + cooldownTicks { continue }
            if !pending.contains(cue) {
                pending.append(cue)
                lastEmitted[cue] = tick
            }
        }
        if pending.count > 8 { pending = Array(pending.prefix(8)) }
    }

    /// 平台层取走本帧待播放音效。
    public mutating func drain() -> [AudioCue] {
        let out = pending
        pending.removeAll()
        return out
    }
}

// MARK: - 确定性动画时间轴

public enum AnimationKind: String, Codable, Equatable, Sendable {
    case selectionPulse
    case moveMarker
    case attackFlash
    case explosion
    case buildProgress
    case spawn
    case abilityEffect
    case alertRing
}

public struct AnimationEvent: Codable, Equatable, Sendable {
    public let id: UInt64
    public let kind: AnimationKind
    public let position: GridPosition
    public let startTick: UInt64
    public let durationTicks: UInt64
    /// 0...1，供渲染层做透明度/缩放插值。
    public var progress: Double?

    public init(id: UInt64, kind: AnimationKind, position: GridPosition,
                startTick: UInt64, durationTicks: UInt64) {
        self.id = id
        self.kind = kind
        self.position = position
        self.startTick = startTick
        self.durationTicks = max(1, durationTicks)
    }

    public func progress(at tick: UInt64) -> Double {
        guard tick >= startTick else { return 0 }
        let elapsed = tick - startTick
        return min(1.0, Double(elapsed) / Double(durationTicks))
    }
}

/// 动画事件表：由表现层基于核心状态差异/命令回执生成，不写回 GameState。
public struct AnimationTimeline: Codable, Equatable, Sendable {
    public var events: [AnimationEvent]
    public var nextID: UInt64

    public init(events: [AnimationEvent] = [], nextID: UInt64 = 1) {
        self.events = events
        self.nextID = max(nextID, (events.map { $0.id }.max() ?? 0) + 1)
    }

    @discardableResult
    public mutating func push(kind: AnimationKind, position: GridPosition,
                              tick: UInt64, durationTicks: UInt64 = 15) -> UInt64 {
        let id = nextID
        nextID += 1
        events.append(AnimationEvent(id: id, kind: kind, position: position,
                                     startTick: tick, durationTicks: durationTicks))
        return id
    }

    /// 返回当前 tick 正在播放的动画（进度已计算，按 id 升序）。
    public func active(at tick: UInt64) -> [AnimationEvent] {
        var out: [AnimationEvent] = []
        for e in events where tick >= e.startTick && tick <= e.startTick + e.durationTicks {
            var copy = e
            copy.progress = e.progress(at: tick)
            out.append(copy)
        }
        return out.sorted { $0.id < $1.id }
    }

    /// 清理过期事件，限制内存增长。
    public mutating func prune(before tick: UInt64) {
        events.removeAll { $0.startTick + $0.durationTicks < tick }
        if events.count > 256 {
            events = Array(events.suffix(256))
        }
    }
}

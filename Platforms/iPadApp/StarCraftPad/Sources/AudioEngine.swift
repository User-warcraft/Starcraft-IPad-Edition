import Foundation
import AVFoundation
import SharedPresentation

/// Phase 7 音效引擎。
/// 使用内存生成的 PCM 短音（无外部素材、无版权风险），由 AVFoundation 前台播放；
/// 无后台音频模式（符合 ASSET_PIPELINE.md 约束）。
final class AudioEngine {
    private var players: [AudioCue: AVAudioPlayer] = [:]
    private var volume: Double = 0.8

    init() {
        configureSession()
    }

    func setVolume(_ volume: Double) {
        self.volume = min(1.0, max(0.0, volume))
    }

    private func configureSession() {
        do {
            try AVAudioSession.sharedInstance().setCategory(.ambient, mode: .default)
            try AVAudioSession.sharedInstance().setActive(true)
        } catch {
            // 模拟器或受限环境下音频不可用时静默降级，不影响游戏逻辑。
        }
    }

    func play(_ cue: AudioCue) {
        guard volume > 0 else { return }
        let player: AVAudioPlayer
        if let cached = players[cue] {
            player = cached
        } else {
            guard let created = makePlayer(for: cue) else { return }
            players[cue] = created
            player = created
        }
        player.currentTime = 0
        player.volume = Float(volume)
        player.play()
    }

    private func makePlayer(for cue: AudioCue) -> AVAudioPlayer? {
        let sampleRate = 22050.0
        let duration = cue.durationSeconds
        let count = Int(sampleRate * duration)
        var pcm = [Int16]()
        pcm.reserveCapacity(count)
        for i in 0..<count {
            let t = Double(i) / sampleRate
            let progress = Double(i) / Double(max(1, count))
            let envelope = min(1.0, t / 0.008) * (1.0 - progress)
            let freq = cue.frequency * (1.0 + cue.frequencySweep * progress)
            let sample = sin(2.0 * .pi * freq * t) * envelope * 0.35
            pcm.append(Int16(max(-1.0, min(1.0, sample)) * 32767.0))
        }
        guard let wav = encodeWAV(samples: pcm, sampleRate: sampleRate) else { return nil }
        return try? AVAudioPlayer(data: wav)
    }

    private func encodeWAV(samples: [Int16], sampleRate: Double) -> Data? {
        var data = Data()
        let byteRate = Int(sampleRate) * 2
        let dataSize = samples.count * 2
        data.append(contentsOf: Array("RIFF".utf8))
        data.append(le32(UInt32(36 + dataSize)))
        data.append(contentsOf: Array("WAVE".utf8))
        data.append(contentsOf: Array("fmt ".utf8))
        data.append(le32(16))
        data.append(le16(1))           // PCM
        data.append(le16(1))           // mono
        data.append(le32(UInt32(sampleRate)))
        data.append(le32(UInt32(byteRate)))
        data.append(le16(2))           // block align
        data.append(le16(16))          // bits per sample
        data.append(contentsOf: Array("data".utf8))
        data.append(le32(UInt32(dataSize)))
        for s in samples {
            data.append(UInt8(truncatingIfNeeded: s))
            data.append(UInt8(truncatingIfNeeded: s >> 8))
        }
        return data
    }

    private func le16(_ v: UInt16) -> Data {
        Data([UInt8(truncatingIfNeeded: v), UInt8(truncatingIfNeeded: v >> 8)])
    }

    private func le32(_ v: UInt32) -> Data {
        Data([
            UInt8(truncatingIfNeeded: v),
            UInt8(truncatingIfNeeded: v >> 8),
            UInt8(truncatingIfNeeded: v >> 16),
            UInt8(truncatingIfNeeded: v >> 24)
        ])
    }
}

private extension AudioCue {
    var frequency: Double {
        switch self {
        case .uiTap: return 620
        case .select: return 740
        case .commandAck: return 520
        case .move: return 440
        case .attack: return 220
        case .gather: return 560
        case .buildStart: return 330
        case .buildComplete: return 880
        case .trainComplete: return 780
        case .ability: return 980
        case .alert: return 300
        case .invalidAction: return 160
        case .victory: return 660
        case .defeat: return 180
        }
    }

    var frequencySweep: Double {
        switch self {
        case .attack, .invalidAction, .defeat: return -0.35
        case .move, .ability, .victory: return 0.35
        default: return 0.05
        }
    }

    var durationSeconds: Double {
        switch self {
        case .victory, .defeat: return 0.45
        case .alert: return 0.22
        default: return 0.12
        }
    }
}

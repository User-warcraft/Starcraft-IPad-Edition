import Foundation
import SharedCore

/// 游戏设置（说明书第 12 章：音量、画面、操作、AI 难度、地图选择记录）。
public struct GameSettings: Codable, Equatable, Sendable {
    public var masterVolume: Double
    public var musicVolume: Double
    public var sfxVolume: Double
    public var showGrid: Bool
    public var showFog: Bool
    public var showDebugHUD: Bool
    public var hudScale: Double
    public var panSpeed: Double
    public var defaultAIDifficulty: String
    public var autoSaveEnabled: Bool
    public var lastMapChoice: String
    public var lastCampaignID: String

    public init(masterVolume: Double = 0.8,
                musicVolume: Double = 0.5,
                sfxVolume: Double = 0.8,
                showGrid: Bool = false,
                showFog: Bool = true,
                showDebugHUD: Bool = false,
                hudScale: Double = 1.0,
                panSpeed: Double = 1.0,
                defaultAIDifficulty: String = "medium",
                autoSaveEnabled: Bool = true,
                lastMapChoice: String = "",
                lastCampaignID: String = "") {
        self.masterVolume = masterVolume
        self.musicVolume = musicVolume
        self.sfxVolume = sfxVolume
        self.showGrid = showGrid
        self.showFog = showFog
        self.showDebugHUD = showDebugHUD
        self.hudScale = hudScale
        self.panSpeed = panSpeed
        self.defaultAIDifficulty = defaultAIDifficulty
        self.autoSaveEnabled = autoSaveEnabled
        self.lastMapChoice = lastMapChoice
        self.lastCampaignID = lastCampaignID
        normalize()
    }

    public mutating func normalize() {
        masterVolume = clamp01(masterVolume)
        musicVolume = clamp01(musicVolume)
        sfxVolume = clamp01(sfxVolume)
        hudScale = min(1.4, max(0.8, hudScale.isFinite ? hudScale : 1.0))
        panSpeed = min(2.5, max(0.4, panSpeed.isFinite ? panSpeed : 1.0))
        if AIDifficulty(rawValue: defaultAIDifficulty) == nil {
            defaultAIDifficulty = "medium"
        }
    }

    private func clamp01(_ value: Double) -> Double {
        min(1.0, max(0.0, value.isFinite ? value : 0.0))
    }

    public var effectiveMusicVolume: Double { masterVolume * musicVolume }
    public var effectiveSfxVolume: Double { masterVolume * sfxVolume }
}

public enum SettingsError: Error, Equatable, CustomStringConvertible {
    case writeFailed(String)
    case readFailed(String)
    case decodeFailed(String)

    public var description: String {
        switch self {
        case .writeFailed(let p): return "设置写入失败: \(p)"
        case .readFailed(let p): return "设置读取失败: \(p)"
        case .decodeFailed(let d): return "设置解码失败: \(d)"
        }
    }
}

/// 设置持久化：损坏时自动回退到默认值，不阻塞启动。
public enum SettingsStore {
    public static func load(from url: URL) -> (settings: GameSettings, recovered: Bool) {
        guard FileManager.default.fileExists(atPath: url.path),
              let data = try? Data(contentsOf: url),
              var decoded = try? JSONDecoder().decode(GameSettings.self, from: data) else {
            return (GameSettings(), false)
        }
        decoded.normalize()
        return (decoded, true)
    }

    public static func save(_ settings: GameSettings, to url: URL) throws {
        var copy = settings
        copy.normalize()
        let data = try JSONEncoder().encode(copy)
        do {
            let dir = url.deletingLastPathComponent()
            if !FileManager.default.fileExists(atPath: dir.path) {
                try FileManager.default.createDirectory(at: dir,
                                                        withIntermediateDirectories: true)
            }
            try data.write(to: url, options: .atomic)
        } catch {
            throw SettingsError.writeFailed(url.path)
        }
    }
}

/// 存档槽元数据（用于「加载游戏」界面）。
public struct SaveSlotInfo: Codable, Equatable, Sendable {
    public let url: URL
    public let campaignID: String?
    public let levelIndex: Int
    public let tick: UInt64
    public let playerCount: Int
    public let formatVersion: Int
}

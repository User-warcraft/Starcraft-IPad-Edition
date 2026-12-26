import Foundation
import SharedCore

/// 选中单位/建筑信息卡。
public struct SelectionCard: Codable, Equatable, Sendable, Identifiable {
    public let id: EntityID
    public let typeKey: String
    public let name: String
    public let ownerID: PlayerID
    public let isBuilding: Bool
    public let position: GridPosition
    public let hp: Double
    public let maxHp: Double
    public let shields: Double
    public let maxShields: Double
    public let energy: Double
    public let energyMax: Int
    public let progress: Double?
    public let statusFlags: [String]
}

/// HUD 命令按钮（纯触控可执行）。
public struct HUDCommand: Codable, Equatable, Sendable, Identifiable {
    public enum Kind: String, Codable, Equatable, Sendable {
        case build, train, research, ability, stop, load, unload, rally
    }

    public let id: String
    public let label: String
    public let kind: Kind
    public let key: String
    public let enabled: Bool
    public let minerals: Int
    public let gas: Int
    public let energy: Int
    public let detail: String?
}

public struct HUDQueueItem: Codable, Equatable, Sendable {
    public let buildingID: EntityID
    public let label: String
    public let remainingTicks: Int
    public let totalTicks: Int
    public var progress: Double {
        totalTicks > 0 ? min(1.0, max(0.0, Double(totalTicks - remainingTicks) / Double(totalTicks))) : 0
    }
}

public struct HUDObjective: Codable, Equatable, Sendable, Identifiable {
    public let id: String
    public let title: String
    public let status: ObjectiveStatus
    public let progress: UInt64
    public let isRequired: Bool
}

public struct DebugStats: Codable, Equatable, Sendable {
    public let tick: UInt64
    public let simulationSeconds: Double
    public let entityCount: Int
    public let visibleEntityCount: Int
    public let fogEnabled: Bool
    public let fps: Double
}

/// HUD 一次性派生视图模型（SwiftUI 直接绑定；更新频率可低于渲染帧率）。
public struct HUDViewModel: Codable, Equatable, Sendable {
    public let playerID: PlayerID
    public let tick: UInt64
    public let minerals: Int
    public let gas: Int
    public let supplyUsed: Int
    public let supplyCap: Int
    public let selection: [SelectionCard]
    public let commands: [HUDCommand]
    public let queue: [HUDQueueItem]
    public let objectives: [HUDObjective]
    public let messages: [String]
    public let alerts: [String]
    public let scenarioStatus: ScenarioStatus?
    public let debug: DebugStats

    public var timeString: String {
        let total = Int(tick / 30)
        return String(format: "%02d:%02d", total / 60, total % 60)
    }

    public static func build(
        state: GameState,
        catalog: ContentCatalog,
        selection: SelectionState,
        playerID: PlayerID,
        fps: Double = 0
    ) -> HUDViewModel {
        let eco = state.economies[playerID] ?? PlayerEconomy(playerID: playerID)
        let selectedIDs = selection.entityIDs.filter { state.entity(withID: $0)?.ownerID == playerID }
        let cards = selectedIDs.compactMap { id -> SelectionCard? in
            guard let e = state.entity(withID: id), let def = catalog.unit(e.typeKey) else { return nil }
            let v = state.vitals[id]
            let prod = state.productionStates[id]
            var status: [String] = []
            if let v = v {
                if v.stunTicks > 0 { status.append("眩晕") }
                if v.stasisTicks > 0 { status.append("冻结") }
                if v.lockdownTicks > 0 { status.append("锁定") }
                if v.plagueTicks > 0 { status.append("瘟疫") }
                if v.stimTicks > 0 { status.append("兴奋剂") }
                if v.cloaked { status.append("隐形") }
                if v.burrowed { status.append("潜地") }
            }
            return SelectionCard(
                id: id, typeKey: e.typeKey, name: def.name, ownerID: e.ownerID,
                isBuilding: def.isBuilding, position: e.position,
                hp: v?.hp ?? Double(def.hp), maxHp: v?.maxHp ?? Double(def.hp),
                shields: v?.shields ?? Double(def.shields),
                maxShields: v?.maxShields ?? Double(def.shields),
                energy: v?.energy ?? 0, energyMax: def.energyMax,
                progress: prod.flatMap { $0.totalTicks > 0 ?
                    Double($0.totalTicks - $0.remainingTicks) / Double($0.totalTicks) : nil },
                statusFlags: status.sorted()
            )
        }

        let commands = buildCommands(state: state, catalog: catalog,
                                     selectedIDs: selectedIDs, economy: eco)
        let queue = state.productionStates.values
            .filter { state.entity(withID: $0.buildingID)?.ownerID == playerID }
            .sorted { $0.buildingID < $1.buildingID }
            .map { p in
                HUDQueueItem(buildingID: p.buildingID,
                             label: catalog.unit(p.typeKey)?.name ?? p.typeKey,
                             remainingTicks: p.remainingTicks,
                             totalTicks: p.totalTicks)
            }
        let objectives = (state.scenarioState?.objectives ?? []).map { o in
            HUDObjective(id: o.id, title: "", status: o.status,
                         progress: o.progress, isRequired: true)
        }
        let messages = (state.scenarioState?.messages ?? []).suffix(6).map { $0.text }
        var alerts: [String] = []
        if eco.supplyCap > 0 && eco.supplyUsed >= eco.supplyCap {
            alerts.append("人口已满，请建造补给建筑")
        }
        if eco.resources.minerals < 50 {
            alerts.append("矿物不足")
        }
        let debug = DebugStats(
            tick: state.tick,
            simulationSeconds: Double(state.tick) / 30.0,
            entityCount: state.entities.count,
            visibleEntityCount: state.visionStates[playerID]?.visibleCells.count ?? 0,
            fogEnabled: state.fogEnabled,
            fps: fps
        )
        return HUDViewModel(
            playerID: playerID, tick: state.tick,
            minerals: eco.resources.minerals, gas: eco.resources.gas,
            supplyUsed: eco.supplyUsed, supplyCap: eco.supplyCap,
            selection: cards, commands: commands, queue: queue,
            objectives: objectives, messages: messages, alerts: alerts,
            scenarioStatus: state.scenarioState?.status, debug: debug
        )
    }

    private static func buildCommands(
        state: GameState,
        catalog: ContentCatalog,
        selectedIDs: [EntityID],
        economy: PlayerEconomy
    ) -> [HUDCommand] {
        guard let firstID = selectedIDs.first,
              let entity = state.entity(withID: firstID),
              let def = catalog.unit(entity.typeKey) else { return [] }
        let vitals = state.vitals[firstID]
        var out: [HUDCommand] = []

        let tech = state.techState(for: entity.ownerID)
        func prereqDetail(_ requires: [String]) -> String? {
            let missing = requires.filter { !tech.hasTech($0) }
            return missing.isEmpty ? nil : "需要前置: \(missing.joined(separator: ", "))"
        }

        if def.isWorker {
            let buildings = catalog.units.values
                .filter { $0.isBuilding && $0.producedAt == def.key }
                .sorted { $0.key < $1.key }
            for b in buildings {
                let affordable = economy.resources.covers(b.cost)
                let prereq = prereqDetail(b.requires)
                out.append(HUDCommand(
                    id: "build:\(b.key)", label: b.name, kind: .build, key: b.key,
                    enabled: affordable && prereq == nil,
                    minerals: b.minerals, gas: b.gas, energy: 0,
                    detail: prereq ?? (affordable ? nil : "资源不足")))
            }
        }

        if def.isBuilding {
            let trainable = catalog.units.values
                .filter { !$0.isBuilding && $0.producedAt == def.key }
                .sorted { $0.key < $1.key }
            for u in trainable {
                let affordable = economy.resources.covers(u.cost)
                let prereq = prereqDetail(u.requires)
                let supplyOK = economy.supplyUsed + u.supply <= economy.supplyCap
                out.append(HUDCommand(
                    id: "train:\(u.key)", label: u.name, kind: .train, key: u.key,
                    enabled: affordable && prereq == nil && supplyOK,
                    minerals: u.minerals, gas: u.gas, energy: 0,
                    detail: prereq ?? (!affordable ? "资源不足" : (!supplyOK ? "人口不足" : nil))))
            }
            let upgrades = catalog.upgrades.values
                .filter { $0.building == def.key }
                .sorted { $0.key < $1.key }
            for up in upgrades {
                let maxed = tech.level(of: up.key) >= up.maxLevel
                let affordable = economy.resources.covers(up.cost)
                let prereq = prereqDetail(up.requires)
                out.append(HUDCommand(
                    id: "research:\(up.key)", label: up.name, kind: .research,
                    key: up.key,
                    enabled: !maxed && affordable && prereq == nil &&
                             state.researchStates[entity.ownerID] == nil,
                    minerals: up.minerals, gas: up.gas, energy: 0,
                    detail: maxed ? "已完成" : (prereq ?? (affordable ? nil : "资源不足"))))
            }
        }

        for abKey in def.abilities.sorted() {
            guard let ab = catalog.ability(abKey) else { continue }
            let energy = vitals?.energy ?? 0
            let cooling = (vitals?.abilityCooldown ?? 0) > 0
            let techOK = ab.requiredTech == nil || state.techState(for: entity.ownerID).hasTech(ab.requiredTech!)
            out.append(HUDCommand(
                id: "ability:\(abKey)", label: ab.name, kind: .ability, key: abKey,
                enabled: !cooling && techOK && energy >= Double(ab.energy),
                minerals: 0, gas: 0, energy: ab.energy,
                detail: cooling ? "冷却中" : (!techOK ? "需要科技" : nil)))
        }

        if def.cargoSlots > 0 {
            out.append(HUDCommand(id: "transport:unload", label: "卸载", kind: .unload,
                                  key: "", enabled: true, minerals: 0, gas: 0, energy: 0,
                                  detail: nil))
        }
        out.append(HUDCommand(id: "command:stop", label: "停止", kind: .stop,
                              key: "", enabled: true, minerals: 0, gas: 0, energy: 0,
                              detail: nil))
        return out
    }
}

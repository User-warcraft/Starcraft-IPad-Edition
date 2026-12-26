import Foundation
import SharedCore

/// 将触控/HUD 命令意图转换为 SharedCore 正式命令，并汇总回执与音效提示。
/// 本层不实现任何游戏逻辑，只做选择集校验、归属校验与命令分发。
public enum CommandRouter {
    public static func dispatch(
        _ intent: CommandIntent,
        simulation: Simulation,
        selection: SelectionState,
        playerID: PlayerID
    ) -> CommandOutcome {
        let state = simulation.state
        guard let catalog = simulation.catalog else {
            return .rejected(.engineRejected, detail: "内容目录不可用")
        }
        let owned = selection.entityIDs.filter { id in
            guard let e = state.entity(withID: id) else { return false }
            return e.ownerID == playerID
        }
        guard !owned.isEmpty else {
            return .rejected(.noSelection, detail: "没有选中己方单位")
        }

        switch intent {
        case .move(let to):
            guard state.map?.isInBounds(to) == true || state.map == nil else {
                return .rejected(.mapOutOfBounds, detail: "目标超出地图边界")
            }
            var issued = 0
            for id in owned {
                if case .issued = simulation.issueMove(entityID: id, to: to) { issued += 1 }
            }
            return issued > 0
                ? CommandOutcome(accepted: true, cues: [.move])
                : .rejected(.engineRejected, detail: "无法移动到目标位置")

        case .attack(let targetID):
            guard let target = state.entity(withID: targetID) else {
                return .rejected(.unknownEntity, detail: "目标不存在")
            }
            let visible = FogOfWarSystem.isEntityVisible(targetID, to: playerID,
                                                         in: state,
                                                         catalog: catalog)
            guard target.ownerID == playerID || visible else {
                return .rejected(.unknownEntity, detail: "目标不可见")
            }
            var issued = 0
            for id in owned {
                if simulation.issueAttack(attackerID: id, targetID: targetID) == .issued {
                    issued += 1
                }
            }
            return issued > 0
                ? CommandOutcome(accepted: true, cues: [.attack])
                : .rejected(.engineRejected, detail: "选中单位无法攻击该目标")

        case .gather(let nodeID):
            guard let node = state.resourceNode(withID: nodeID), node.remaining > 0 else {
                return .rejected(.unknownEntity, detail: "资源节点不存在或已耗尽")
            }
            let workers = owned.filter { state.workerStates[$0] != nil }
            guard !workers.isEmpty else {
                return .rejected(.engineRejected, detail: "需要选中工人")
            }
            var issued = 0
            for id in workers {
                if simulation.issueGather(workerID: id, nodeID: nodeID) == .issued { issued += 1 }
            }
            return issued > 0
                ? CommandOutcome(accepted: true, cues: [.gather])
                : .rejected(.engineRejected, detail: "无法下发采集命令")

        case .build(let typeKey, let at):
            guard let def = simulation.catalog?.unit(typeKey), def.isBuilding else {
                return .rejected(.unknownType, detail: "未知建筑类型: \(typeKey)")
            }
            guard state.map?.isInBounds(at) == true || state.map == nil else {
                return .rejected(.mapOutOfBounds, detail: "建造位置越界")
            }
            let builders = owned.filter { id in
                guard let e = state.entity(withID: id) else { return false }
                return simulation.catalog?.unit(e.typeKey)?.isWorker == true
            }
            guard let builder = builders.first else {
                return .rejected(.noSelection, detail: "需要选中工人以建造")
            }
            let result = simulation.issueBuild(typeKey: typeKey, at: at, builderID: builder)
            return result == .issued
                ? CommandOutcome(accepted: true, cues: [.buildStart])
                : .rejected(.engineRejected, detail: result.description)

        case .train(let typeKey, let buildingID):
            guard owned.contains(buildingID) else {
                return .rejected(.notOwned, detail: "生产建筑不在选择集中")
            }
            guard simulation.catalog?.unit(typeKey) != nil else {
                return .rejected(.unknownType, detail: "未知单位类型: \(typeKey)")
            }
            let result = simulation.issueTrain(typeKey: typeKey, from: buildingID)
            return result == .issued
                ? CommandOutcome(accepted: true, cues: [.commandAck])
                : .rejected(.engineRejected, detail: result.description)

        case .research(let upgradeKey, let buildingID):
            guard owned.contains(buildingID) else {
                return .rejected(.notOwned, detail: "研究建筑不在选择集中")
            }
            guard simulation.catalog?.upgrade(upgradeKey) != nil else {
                return .rejected(.unknownType, detail: "未知升级: \(upgradeKey)")
            }
            let result = simulation.issueResearch(upgradeKey: upgradeKey,
                                                  playerID: playerID,
                                                  buildingID: buildingID)
            return result == .issued
                ? CommandOutcome(accepted: true, cues: [.commandAck])
                : .rejected(.engineRejected, detail: result.description)

        case .cast(let abilityKey, let targetID, let at):
            guard simulation.catalog?.ability(abilityKey) != nil else {
                return .rejected(.unknownType, detail: "未知技能: \(abilityKey)")
            }
            var issued = 0
            for id in owned {
                if simulation.castAbility(abilityKey: abilityKey, casterID: id,
                                          targetID: targetID, at: at) == .cast {
                    issued += 1
                }
            }
            return issued > 0
                ? CommandOutcome(accepted: true, cues: [.ability])
                : .rejected(.engineRejected, detail: "技能释放失败")

        case .load(let transportID, let passengerID):
            guard owned.contains(transportID), owned.contains(passengerID) else {
                return .rejected(.notOwned, detail: "运输单位与乘客均需己方选中")
            }
            let result = simulation.issueLoad(transportID: transportID,
                                              passengerID: passengerID)
            return result == .issued
                ? CommandOutcome(accepted: true, cues: [.commandAck])
                : .rejected(.engineRejected, detail: result.description)

        case .unload(let transportID, let at):
            guard owned.contains(transportID) else {
                return .rejected(.notOwned, detail: "运输单位不在选择集中")
            }
            let result = simulation.issueUnload(transportID: transportID, at: at)
            return result == .issued
                ? CommandOutcome(accepted: true, cues: [.move])
                : .rejected(.engineRejected, detail: result.description)

        case .stop:
            var stopped = 0
            for id in owned where simulation.issueStop(entityID: id) { stopped += 1 }
            return stopped > 0
                ? CommandOutcome(accepted: true, cues: [.commandAck])
                : .rejected(.engineRejected)
        }
    }
}

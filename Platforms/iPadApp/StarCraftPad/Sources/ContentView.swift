import SwiftUI
import SharedCore
import SharedPresentation

/// Phase 7 完整 iPad 界面：菜单栈 + 游戏 HUD + 触控地图画布。
/// HUD 布局对齐《星际争霸》原版（Brood War）界面惯例：
/// 顶部悬浮资源条 + 底部金属控制台（小地图 | 单位信息 | 3×3 命令卡）。
struct ContentView: View {
    @StateObject private var host = GameHost()

    var body: some View {
        Group {
            switch host.menu {
            case .mainMenu: MenuRootView()
            case .campaign: CampaignSelectView()
            case .skirmish: SkirmishSetupView()
            case .loadGame: LoadGameView()
            case .settings: SettingsView()
            case .about: AboutView()
            case .inGame, .pause: GamePlayView()
            }
        }
        .environmentObject(host)
        .onAppear { host.refreshLibrary() }
        .alert("提示", isPresented: Binding(
            get: { host.lastError != nil },
            set: { if !$0 { host.lastError = nil } }
        )) {
            Button("确定", role: .cancel) {}
        } message: {
            Text(host.lastError ?? "")
        }
    }
}

// MARK: - 原版风格色板（Brood War HUD 惯例色）

private enum SCTheme {
    /// 控制台金属底色（深灰棕）
    static let panelBase = Color(red: 0.13, green: 0.12, blue: 0.10)
    /// 控制台高光/斜面
    static let panelEdge = Color(red: 0.28, green: 0.25, blue: 0.19)
    /// 命令卡按钮亮面
    static let buttonLit = Color(red: 0.30, green: 0.26, blue: 0.16)
    /// 命令卡按钮暗面（不可用）
    static let buttonDim = Color(red: 0.10, green: 0.10, blue: 0.09)
    /// 菜单/标题金色
    static let gold = Color(red: 0.94, green: 0.80, blue: 0.28)
    /// 资源数字：矿（亮蓝白）
    static let mineralText = Color(red: 0.62, green: 0.82, blue: 1.0)
    /// 人口数字
    static let supplyText = Color(red: 0.95, green: 0.90, blue: 0.55)

    static let panelGradient = LinearGradient(
        colors: [Color(red: 0.18, green: 0.16, blue: 0.13),
                 Color(red: 0.10, green: 0.09, blue: 0.08)],
        startPoint: .top, endPoint: .bottom)
}

// MARK: - 菜单栈

private struct MenuRootView: View {
    @EnvironmentObject var host: GameHost

    var body: some View {
        VStack(spacing: 18) {
            Text("STARCRAFT: iPad EDITION")
                .font(.system(size: 34, weight: .black, design: .monospaced))
                .foregroundColor(SCTheme.gold)
                .shadow(color: .black, radius: 2, x: 1, y: 1)
            Text("v0.8.0 — 完整 iPad 体验")
                .font(.subheadline)
                .foregroundColor(.secondary)

            VStack(spacing: 10) {
                menuButton("单人战役") { host.enterMenu(.campaign) }
                menuButton("自定义游戏") { host.enterMenu(.skirmish) }
                menuButton("加载游戏") { host.refreshLibrary(); host.enterMenu(.loadGame) }
                menuButton("设置") { host.enterMenu(.settings) }
                menuButton("版本信息") { host.enterMenu(.about) }
            }
            .frame(width: 320)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(red: 0.04, green: 0.04, blue: 0.07).ignoresSafeArea())
    }

    private func menuButton(_ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(.headline, design: .monospaced))
                .frame(maxWidth: .infinity)
                .padding(.vertical, 12)
                .background(
                    LinearGradient(colors: [SCTheme.panelEdge, SCTheme.panelBase],
                                   startPoint: .top, endPoint: .bottom)
                )
                .overlay(Rectangle().stroke(SCTheme.gold.opacity(0.55)))
        }
        .buttonStyle(.plain)
        .foregroundColor(.white)
    }
}

private struct CampaignSelectView: View {
    @EnvironmentObject var host: GameHost

    var body: some View {
        VStack(spacing: 14) {
            Text("单人战役").font(.title.bold())
            ScrollView {
                VStack(spacing: 12) {
                    ForEach(host.availableCampaigns, id: \.self) { id in
                        VStack(alignment: .leading, spacing: 8) {
                            Text(id).font(.headline)
                            HStack(spacing: 8) {
                                ForEach(0..<3, id: \.self) { level in
                                    Button("第 \(level + 1) 关") {
                                        host.startCampaign(id: id, levelIndex: level)
                                    }
                                    .buttonStyle(.borderedProminent)
                                }
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding()
                        .background(Color.white.opacity(0.06))
                        .cornerRadius(10)
                    }
                }
            }
            Button("返回主菜单") { host.enterMenu(.mainMenu) }.buttonStyle(.bordered)
        }
        .padding(28)
        .background(Color(red: 0.04, green: 0.04, blue: 0.07).ignoresSafeArea())
        .foregroundColor(.white)
    }
}

private struct SkirmishSetupView: View {
    @EnvironmentObject var host: GameHost
    @State private var mapFile = "maps/test_map_06_mission01.json"
    @State private var race: Race = .terran
    @State private var difficulty: AIDifficulty = .medium

    var body: some View {
        VStack(spacing: 16) {
            Text("自定义游戏").font(.title.bold())
            VStack(alignment: .leading, spacing: 8) {
                Text("地图").font(.headline)
                Picker("地图", selection: $mapFile) {
                    ForEach(host.availableMaps, id: \.self) { Text($0).tag($0) }
                }
                .pickerStyle(.menu)
                Text("种族").font(.headline)
                Picker("种族", selection: $race) {
                    Text("人族 Terran").tag(Race.terran)
                    Text("神族 Protoss").tag(Race.protoss)
                    Text("虫族 Zerg").tag(Race.zerg)
                }
                .pickerStyle(.segmented)
                Text("AI 难度").font(.headline)
                Picker("AI 难度", selection: $difficulty) {
                    Text("简单").tag(AIDifficulty.easy)
                    Text("中等").tag(AIDifficulty.medium)
                    Text("困难").tag(AIDifficulty.hard)
                }
                .pickerStyle(.segmented)
            }
            .frame(width: 420)
            HStack(spacing: 16) {
                Button("开始游戏") {
                    host.startSkirmish(mapFile: mapFile, race: race, difficulty: difficulty)
                }
                .buttonStyle(.borderedProminent)
                Button("返回") { host.enterMenu(.mainMenu) }.buttonStyle(.bordered)
            }
        }
        .padding(28)
        .background(Color(red: 0.04, green: 0.04, blue: 0.07).ignoresSafeArea())
        .foregroundColor(.white)
        .onAppear {
            if !host.availableMaps.isEmpty { mapFile = host.availableMaps[0] }
        }
    }
}

private struct LoadGameView: View {
    @EnvironmentObject var host: GameHost

    var body: some View {
        VStack(spacing: 14) {
            Text("加载游戏").font(.title.bold())
            ScrollView {
                VStack(spacing: 8) {
                    ForEach(host.saveSlots, id: \.url) { slot in
                        Button {
                            host.loadGame(slot.url)
                        } label: {
                            HStack {
                                VStack(alignment: .leading) {
                                    Text(slot.url.lastPathComponent).font(.headline)
                                    Text("战役: \(slot.campaignID ?? "自定义") · 关卡 \(slot.levelIndex + 1) · tick \(slot.tick)")
                                        .font(.caption).foregroundColor(.secondary)
                                }
                                Spacer()
                                Image(systemName: "chevron.right")
                            }
                            .padding()
                            .background(Color.white.opacity(0.06))
                            .cornerRadius(8)
                        }
                        .buttonStyle(.plain)
                        .foregroundColor(.white)
                    }
                    if host.saveSlots.isEmpty {
                        Text("暂无存档").foregroundColor(.secondary)
                    }
                }
            }
            .frame(width: 480)
            Button("返回主菜单") { host.enterMenu(.mainMenu) }.buttonStyle(.bordered)
        }
        .padding(28)
        .background(Color(red: 0.04, green: 0.04, blue: 0.07).ignoresSafeArea())
        .foregroundColor(.white)
    }
}

private struct SettingsView: View {
    @EnvironmentObject var host: GameHost

    var body: some View {
        VStack(spacing: 14) {
            Text("设置").font(.title.bold())
            VStack(alignment: .leading, spacing: 12) {
                slider("主音量", value: $host.settings.masterVolume)
                slider("音乐音量", value: $host.settings.musicVolume)
                slider("音效音量", value: $host.settings.sfxVolume)
                slider("HUD 缩放", value: $host.settings.hudScale, range: 0.8...1.4)
                slider("镜头平移速度", value: $host.settings.panSpeed, range: 0.4...2.5)
                Toggle("显示网格", isOn: $host.settings.showGrid)
                Toggle("启用战争迷雾显示", isOn: $host.settings.showFog)
                Toggle("显示调试 HUD（FPS/Tick）", isOn: $host.settings.showDebugHUD)
                Toggle("自动存档（每 60 秒）", isOn: $host.settings.autoSaveEnabled)
            }
            .frame(width: 420)
            Button("返回主菜单") { host.enterMenu(.mainMenu) }.buttonStyle(.bordered)
        }
        .padding(28)
        .background(Color(red: 0.04, green: 0.04, blue: 0.07).ignoresSafeArea())
        .foregroundColor(.white)
    }

    private func slider(_ title: String, value: Binding<Double>,
                        range: ClosedRange<Double> = 0...1) -> some View {
        VStack(alignment: .leading) {
            Text("\(title): \(Int(value.wrappedValue * 100))%")
            Slider(value: value, in: range)
        }
    }
}

private struct AboutView: View {
    @EnvironmentObject var host: GameHost

    var body: some View {
        VStack(spacing: 14) {
            Text("版本信息").font(.title.bold())
            Text("StarCraft: iPad Edition v0.8.0")
            Text("唯一正式核心：Swift SharedCore（固定 30Hz 确定性模拟）")
            Text("表现层：SharedPresentation + SpriteKit / SwiftUI / AVFoundation")
            Text("接口响应：\(host.session.dataRoot.path)")
                .font(.caption).foregroundColor(.secondary)
            Button("返回主菜单") { host.enterMenu(.mainMenu) }.buttonStyle(.bordered)
        }
        .padding(28)
        .background(Color(red: 0.04, green: 0.04, blue: 0.07).ignoresSafeArea())
        .foregroundColor(.white)
    }
}

// MARK: - 游戏内 HUD（原版 Brood War 布局）

private struct GamePlayView: View {
    @EnvironmentObject var host: GameHost

    var body: some View {
        ZStack {
            MapCanvasView(host: host)
                .ignoresSafeArea()
            HUDOverlay()
                .allowsHitTesting(true)
            if host.menu == .pause {
                Color.black.opacity(0.55).ignoresSafeArea()
                VStack(spacing: 14) {
                    Text("游戏暂停").font(.title.bold())
                    Button("继续") { host.session.resume(); host.publishState() }
                        .buttonStyle(.borderedProminent)
                    Button("保存游戏") { host.saveGame() }.buttonStyle(.bordered)
                    Button("重新开始") { host.session.reset(); host.publishState() }
                        .buttonStyle(.bordered)
                    Button("读取存档") { host.refreshLibrary(); host.enterMenu(.loadGame) }
                        .buttonStyle(.bordered)
                    Button("返回主菜单") { host.enterMenu(.mainMenu) }.buttonStyle(.bordered)
                }
                .foregroundColor(.white)
                .padding(28)
                .background(SCTheme.panelBase)
                .overlay(Rectangle().stroke(SCTheme.panelEdge))
            }
        }
    }
}

/// 原版布局：顶部左上资源条（悬浮于画面上）+ 底部整条金属控制台。
private struct HUDOverlay: View {
    @EnvironmentObject var host: GameHost

    var body: some View {
        ZStack(alignment: .top) {
            VStack(spacing: 0) {
                Spacer()
                if let hud = host.hud, !hud.alerts.isEmpty {
                    // 原版式红色警报条（基地遇袭等）
                    Text(hud.alerts.prefix(2).joined(separator: " | "))
                        .font(.system(size: 12, weight: .bold, design: .monospaced))
                        .foregroundColor(Color(red: 1.0, green: 0.35, blue: 0.30))
                        .padding(.horizontal, 10).padding(.vertical, 4)
                        .background(Color.black.opacity(0.7))
                        .cornerRadius(4)
                        .padding(.bottom, 4)
                }
                if let msg = host.statusMessage {
                    Text(msg)
                        .font(.caption)
                        .padding(.horizontal, 12).padding(.vertical, 4)
                        .background(Color.black.opacity(0.65))
                        .foregroundColor(SCTheme.gold)
                        .cornerRadius(4)
                        .padding(.bottom, 6)
                }
                SCConsolePanel()
            }
            VStack(spacing: 0) {
                HStack(alignment: .top, spacing: 10) {
                    SCResourceStrip()
                    Spacer()
                    VStack(alignment: .trailing, spacing: 4) {
                        HStack(spacing: 6) {
                            if let hud = host.hud, host.settings.showDebugHUD {
                                debugChip("FPS \(Int(hud.debug.fps))")
                                debugChip("T \(hud.tick)")
                            }
                            Button("加选") {
                                host.setAdditiveSelection(
                                    !host.session.gestureRouter.additiveSelectionEnabled)
                            }
                            .buttonStyle(.bordered)
                            .font(.caption2)
                            Button("暂停") { host.session.pause(); host.publishState() }
                                .buttonStyle(.bordered)
                            Button("取消") { _ = host.session.handle(.cancel); host.publishState() }
                                .buttonStyle(.bordered)
                        }
                        if host.hud != nil {
                            Text("时间 \(host.hud!.timeString)")
                                .font(.system(size: 12, weight: .bold, design: .monospaced))
                                .foregroundColor(.white.opacity(0.85))
                        }
                    }
                }
                .padding(.horizontal, 8).padding(.top, 8)
                if host.session.targeting != .none {
                    Text(targetingText)
                        .font(.caption)
                        .padding(.horizontal, 12).padding(.vertical, 4)
                        .background(Color.black.opacity(0.65))
                        .foregroundColor(.yellow)
                        .cornerRadius(4)
                        .padding(.top, 4)
                }
                Spacer()
            }
        }
        .padding(.horizontal, 6)
        .padding(.bottom, 4)
    }

    private var targetingText: String {
        switch host.session.targeting {
        case .build(let key): return "建造落点: \(key)（点击地图确认 / 取消）"
        case .ability(let key): return "技能目标: \(key)（点击目标 / 取消）"
        case .load: return "选择装载单位"
        default: return ""
        }
    }

    private func debugChip(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 11, weight: .bold, design: .monospaced))
            .foregroundColor(.orange)
            .padding(.horizontal, 6).padding(.vertical, 3)
            .background(Color.black.opacity(0.55))
            .cornerRadius(3)
    }
}

/// 原版 SC1 顶部资源条：矿/气/人口，半透明黑底、等宽数字。
private struct SCResourceStrip: View {
    @EnvironmentObject var host: GameHost

    var body: some View {
        if let hud = host.hud {
            HStack(spacing: 16) {
                resource(icon: "diamond.fill",
                         color: SCTheme.mineralText, value: "\(hud.minerals)")
                resource(icon: "drop.fill",
                         color: .green, value: "\(hud.gas)")
                resource(icon: "person.2.fill",
                         color: SCTheme.supplyText,
                         value: "\(hud.supplyUsed)/\(hud.supplyCap)")
            }
            .font(.system(size: 15, weight: .bold, design: .monospaced))
            .padding(.horizontal, 12).padding(.vertical, 6)
            .background(Color.black.opacity(0.55))
            .cornerRadius(4)
        }
    }

    private func resource(icon: String, color: Color, value: String) -> some View {
        HStack(spacing: 5) {
            Image(systemName: icon).font(.system(size: 12)).foregroundColor(color)
            Text(value)
                .font(.system(size: 15, weight: .bold, design: .monospaced))
                .foregroundColor(.white)
                .frame(minWidth: 42, alignment: .leading)
        }
    }
}

/// 原版 SC1 底部控制台：小地图 | 单位信息 | 3×3 命令卡。
private struct SCConsolePanel: View {
    @EnvironmentObject var host: GameHost

    var body: some View {
        HStack(spacing: 0) {
            // 左：小地图
            VStack(spacing: 4) {
                if let snap = host.snapshot {
                    MinimapView(snapshot: snap, host: host)
                } else {
                    Rectangle().fill(Color.black)
                        .frame(width: 176, height: 116)
                }
            }
            .frame(width: 192)
            .padding(.horizontal, 6)

            divider

            // 中：单位信息（头像 + 状态条 / 多选统计）+ 生产队列
            SelectionInfoSection()
                .frame(maxWidth: .infinity)

            divider

            // 右：3×3 命令卡（原版 SC1 命令卡为 3 列 × 3 行）
            CommandCardSection()
                .frame(width: 186)
        }
        .frame(height: 148)
        .background(SCTheme.panelGradient)
        .overlay(
            Rectangle().stroke(SCTheme.panelEdge, lineWidth: 1)
        )
    }

    private var divider: some View {
        Rectangle()
            .fill(SCTheme.panelEdge.opacity(0.8))
            .frame(width: 1, height: 128)
    }
}

// MARK: - 单位信息区

private struct SelectionInfoSection: View {
    @EnvironmentObject var host: GameHost

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            if let hud = host.hud {
                if hud.selection.count == 1, let card = hud.selection.first {
                    singleUnitInfo(card)
                } else if hud.selection.count > 1 {
                    multiUnitInfo(hud.selection)
                } else {
                    emptySelectionInfo(hud.objectives, messages: hud.messages)
                }
                if !hud.queue.isEmpty {
                    Text("生产队列: " + hud.queue
                        .map { "\($0.label) \(Int($0.progress * 100))%" }
                        .joined(separator: " · "))
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundColor(.orange)
                        .lineLimit(2)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
    }

    /// 无选中：显示任务目标（原版在无选中时显示 Mission Objectives）
    private func emptySelectionInfo(_ objectives: [HUDObjective],
                                    messages: [String]) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("任务目标")
                .font(.system(size: 12, weight: .bold, design: .monospaced))
                .foregroundColor(SCTheme.gold)
            ForEach(objectives.prefix(4)) { obj in
                HStack(spacing: 4) {
                    Text(obj.status == .completed ? "✓" : "•")
                        .foregroundColor(obj.status == .completed ? .green : .white)
                    Text(obj.title.isEmpty ? obj.id : obj.title)
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundColor(.white.opacity(0.85))
                        .lineLimit(1)
                    Spacer()
                    Text("\(obj.progress)")
                        .font(.system(size: 10, design: .monospaced))
                        .foregroundColor(.gray)
                }
            }
            if objectives.isEmpty {
                Text("点击或框选己方单位")
                    .font(.caption)
                    .foregroundColor(.gray)
            }
            ForEach(messages.suffix(2), id: \.self) { msg in
                Text(msg)
                    .font(.system(size: 10, design: .monospaced))
                    .foregroundColor(.yellow)
                    .lineLimit(1)
            }
        }
    }

    /// 单个单位：原版式头像 + 名称 + HP/盾/能量条 + 状态标记
    private func singleUnitInfo(_ card: SelectionCard) -> some View {
        HStack(alignment: .top, spacing: 10) {
            // 头像（占位：名称首字 + 底色）
            ZStack {
                Rectangle()
                    .fill(LinearGradient(
                        colors: [Color(red: 0.22, green: 0.24, blue: 0.20),
                                 Color(red: 0.10, green: 0.11, blue: 0.09)],
                        startPoint: .top, endPoint: .bottom))
                Text(String(card.name.prefix(1)))
                    .font(.system(size: 22, weight: .black))
                    .foregroundColor(.white.opacity(0.9))
            }
            .frame(width: 46, height: 46)
            .overlay(Rectangle().stroke(SCTheme.panelEdge, lineWidth: 1))

            VStack(alignment: .leading, spacing: 4) {
                Text(card.name)
                    .font(.system(size: 13, weight: .bold, design: .monospaced))
                    .foregroundColor(.white)
                    .lineLimit(1)
                bar(label: "HP", ratio: card.maxHp > 0 ? card.hp / card.maxHp : 0,
                    text: "\(Int(card.hp))/\(Int(card.maxHp))",
                    fillColor: barColor(card.maxHp > 0 ? card.hp / card.maxHp : 0))
                if card.maxShields > 0 {
                    bar(label: "盾", ratio: card.maxShields > 0 ? card.shields / card.maxShields : 0,
                        text: "\(Int(card.shields))/\(Int(card.maxShields))",
                        fillColor: .blue)
                }
                if card.energyMax > 0 {
                    bar(label: "能", ratio: Double(card.energy) / Double(card.energyMax),
                        text: "\(Int(card.energy))/\(card.energyMax)",
                        fillColor: .purple)
                }
                if !card.statusFlags.isEmpty {
                    Text(card.statusFlags.joined(separator: " · "))
                        .font(.system(size: 10))
                        .foregroundColor(.orange)
                        .lineLimit(1)
                }
                if let p = card.progress {
                    ProgressView(value: p).tint(.orange).frame(height: 6)
                }
            }
        }
    }

    /// 多个单位：原版式类型统计（图标格 + 数量）
    private func multiUnitInfo(_ cards: [SelectionCard]) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("已选 \(cards.count) 个单位")
                .font(.system(size: 12, weight: .bold, design: .monospaced))
                .foregroundColor(.white)
            // 按类型聚合，显示 [头像格 × 数量]
            let grouped = Dictionary(grouping: cards, by: { $0.name })
            let order = cards.map { $0.name }.removeDuplicates()
            LazyVGrid(columns: Array(repeating: GridItem(.fixed(56), spacing: 4), count: 5),
                      alignment: .leading, spacing: 4) {
                ForEach(order, id: \.self) { name in
                    let count = grouped[name]?.count ?? 0
                    VStack(spacing: 1) {
                        ZStack {
                            Rectangle().fill(SCTheme.buttonLit)
                            Text(String(name.prefix(1)))
                                .font(.system(size: 14, weight: .black))
                                .foregroundColor(.white)
                        }
                        .frame(width: 30, height: 30)
                        .overlay(Rectangle().stroke(SCTheme.panelEdge, lineWidth: 1))
                        Text("×\(count)")
                            .font(.system(size: 10, design: .monospaced))
                            .foregroundColor(.white)
                    }
                }
            }
            // 多选时显示首单位血条（原版在多选面板不显示单条血条，此处保留第一张卡）
            if let first = cards.first {
                bar(label: "HP", ratio: first.maxHp > 0 ? first.hp / first.maxHp : 0,
                    text: "\(Int(first.hp))/\(Int(first.maxHp))",
                    fillColor: barColor(first.maxHp > 0 ? first.hp / first.maxHp : 0))
            }
        }
    }

    /// 原版式状态条：黑底 + 彩色填充 + 等宽数字
    private func bar(label: String, ratio: Double, text: String, fillColor: Color) -> some View {
        HStack(spacing: 4) {
            Text(label)
                .font(.system(size: 9, design: .monospaced))
                .foregroundColor(.gray)
                .frame(width: 14, alignment: .leading)
            ZStack(alignment: .leading) {
                Rectangle().fill(Color.black.opacity(0.8))
                GeometryReader { geo in
                    Rectangle()
                        .fill(fillColor)
                        .frame(width: geo.size.width * max(0, min(1, ratio)))
                }
            }
            .frame(width: 110, height: 8)
            .overlay(Rectangle().stroke(Color.black.opacity(0.6), lineWidth: 0.5))
            Text(text)
                .font(.system(size: 10, design: .monospaced))
                .foregroundColor(.white)
        }
    }

    private func barColor(_ ratio: Double) -> Color {
        ratio > 0.5 ? .green : (ratio > 0.25 ? .orange : .red)
    }
}

// MARK: - 命令卡（3×3，原版 SC1 布局）

private struct CommandCardSection: View {
    @EnvironmentObject var host: GameHost

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            if let hud = host.hud, !hud.commands.isEmpty {
                ScrollView(.vertical, showsIndicators: false) {
                    LazyVGrid(columns: Array(repeating: GridItem(.fixed(56), spacing: 3), count: 3),
                              alignment: .leading, spacing: 3) {
                        ForEach(hud.commands) { cmd in
                            SCCommandButton(cmd: cmd) {
                                host.activate(cmd)
                            }
                        }
                    }
                }
            } else {
                Text("命令卡")
                    .font(.system(size: 10, design: .monospaced))
                    .foregroundColor(.gray)
            }
        }
        .padding(.horizontal, 6)
        .padding(.vertical, 6)
    }
}

/// 原版式命令卡按钮：方形斜面、亮/暗两态、费用小字。
private struct SCCommandButton: View {
    let cmd: HUDCommand
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 1) {
                Text(cmd.label)
                    .font(.system(size: 11, weight: .bold, design: .monospaced))
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .foregroundColor(cmd.enabled ? .white : .gray)
                if cmd.minerals > 0 || cmd.gas > 0 {
                    Text("\(cmd.minerals)M\(cmd.gas > 0 ? "+\(cmd.gas)G" : "")")
                        .font(.system(size: 9, design: .monospaced))
                        .foregroundColor(cmd.enabled ? SCTheme.mineralText : .gray)
                } else if cmd.energy > 0 {
                    Text("\(cmd.energy)E")
                        .font(.system(size: 9, design: .monospaced))
                        .foregroundColor(cmd.enabled ? .purple : .gray)
                } else {
                    Spacer().frame(height: 9)
                }
            }
            .frame(width: 56, height: 42)
            .background(cmd.enabled ? SCTheme.buttonLit : SCTheme.buttonDim)
            .overlay(
                Rectangle().stroke(
                    cmd.enabled ? SCTheme.panelEdge : Color.black.opacity(0.5),
                    lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
        .disabled(!cmd.enabled)
        .help(cmd.detail ?? "")
    }
}

// MARK: - 小地图

/// 小地图：SwiftUI Canvas 直接消费 PresentationSnapshot.minimap，点击可居中镜头。
/// 配色对齐原版：可行走地面偏绿、高低地棕色、迷雾黑、己方蓝/敌方红光点。
private struct MinimapView: View {
    let snapshot: PresentationSnapshot
    @ObservedObject var host: GameHost

    var body: some View {
        let m = snapshot.minimap
        Canvas { context, size in
            let cellW = size.width / Double(max(1, m.width))
            let cellH = size.height / Double(max(1, m.height))
            for y in 0..<m.height {
                for x in 0..<m.width {
                    let idx = y * m.width + x
                    guard idx < m.terrain.count, idx < m.fog.count else { continue }
                    let fog = m.fog[idx]
                    let rect = CGRect(x: Double(x) * cellW, y: Double(y) * cellH,
                                      width: cellW + 0.5, height: cellH + 0.5)
                    let base: Color
                    switch m.terrain[idx] {
                    case .water: base = Color(red: 0.08, green: 0.18, blue: 0.38)
                    case .wall: base = Color(red: 0.38, green: 0.35, blue: 0.30)
                    case .highGround: base = Color(red: 0.42, green: 0.40, blue: 0.26)
                    default: base = Color(red: 0.16, green: 0.30, blue: 0.12)
                    }
                    let color: Color = fog == .hidden ? .black :
                        (fog == .explored ? Color.black.opacity(0.6) : base)
                    context.fill(Path(rect), with: .color(color))
                }
            }
            for blip in m.blips {
                let color: Color
                if blip.kind == "mineral" { color = SCTheme.mineralText }
                else if blip.kind == "gas" { color = .green }
                else { color = blip.ownerID == snapshot.viewerPlayerID
                        ? Color(red: 0.30, green: 0.55, blue: 0.95)
                        : Color(red: 0.90, green: 0.20, blue: 0.15) }
                let rect = CGRect(x: Double(blip.x) * cellW,
                                  y: Double(blip.y) * cellH,
                                  width: max(2, cellW), height: max(2, cellH))
                context.fill(Path(rect), with: .color(color))
            }
            let vp = m.viewport
            let rect = CGRect(x: vp.minX * cellW, y: vp.minY * cellH,
                              width: vp.width * cellW, height: vp.height * cellH)
            context.stroke(Path(rect), with: .color(.white), lineWidth: 1)
        }
        .frame(width: 176, height: 116)
        .background(Color.black)
        .border(SCTheme.panelEdge, width: 1)
        // SpatialTapGesture.Value 提供局部坐标 location；TapGesture.Value 为 Void，无法取点击点。
        // 坐标仍按小地图 176×116 的局部帧换算为 GridPosition，保持原有居中语义。
        .gesture(SpatialTapGesture().onEnded { value in
            let w = Double(max(1, m.width))
            let h = Double(max(1, m.height))
            let grid = GridPosition(x: Int(value.location.x / 176.0 * w),
                                    y: Int(value.location.y / 116.0 * h))
            host.session.camera.center(on: grid,
                                       mapWidth: snapshot.mapWidth,
                                       mapHeight: snapshot.mapHeight)
            host.publishState()
        })
    }
}

/// 仅用于按首次出现顺序去重显示名称；约束 Element: Hashable，避免放宽核心类型约束。
private extension Array where Element: Hashable {
    func removeDuplicates() -> [Element] {
        var seen = Set<Element>()
        return filter { seen.insert($0).inserted }
    }
}

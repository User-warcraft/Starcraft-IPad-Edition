import SwiftUI

/// iPad App 入口（Phase 7 完整体验）。
/// 横屏约束由 Info.plist 的 UISupportedInterfaceOrientations~ipad 控制。
@main
struct StarCraftPadApp: App {
    var body: some Scene {
        WindowGroup {
            ContentView()
                .statusBar(hidden: true)
                .persistentSystemOverlays(.hidden)
        }
    }
}

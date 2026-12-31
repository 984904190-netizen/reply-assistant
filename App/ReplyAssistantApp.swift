import SwiftUI

@main
struct ReplyAssistantApp: App {
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            ContentView()
                .task {
                    // 一打开就先自己联网学一轮（隔 6 小时才真拉，不刷流量）
                    await LearnPackStore.shared.autoCheckIfDue()
                }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active {
                Task { await LearnPackStore.shared.autoCheckIfDue() }
            }
        }
    }
}

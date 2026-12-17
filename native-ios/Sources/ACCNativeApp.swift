import SwiftUI

@main
struct ACCNativeApp: App {
    @StateObject private var app = AppModel()

    var body: some Scene {
        WindowGroup {
            Group {
                #if DEBUG
                // 带 -uiDebug 启动参数时走调试入口（跳过登录，直接进设置页/更新弹窗）
                if ProcessInfo.processInfo.arguments.contains("-uiDebug") {
                    DebugHarness()
                } else {
                    RootView()
                        .onAppear {
                            if app.phase == .probing { app.start() }
                            PkgStore.shared.autoCleanIfNeeded()
                        }
                }
                #else
                RootView()
                    .onAppear {
                        if app.phase == .probing { app.start() }
                        PkgStore.shared.autoCleanIfNeeded()
                    }
                #endif
            }
            .environmentObject(app)
            .tint(Color(red: 0.12, green: 0.42, blue: 0.92))
        }
    }
}

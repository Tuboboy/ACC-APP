import SwiftUI

@main
struct ACCNativeApp: App {
    @StateObject private var app = AppModel()

    init() {
        ACCTheme.applyListAppearance()
    }

    @UIApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    @Environment(\.scenePhase) private var scenePhase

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
                            QrCache.shared.prefetch(base: app.base ?? "https://acc.240513.xyz")
                            PkgStore.shared.autoCleanIfNeeded()
                            SharedInbox.consume()
                        }
                }
                #else
                RootView()
                    .onAppear {
                        if app.phase == .probing { app.start() }
                        QrCache.shared.prefetch(base: app.base ?? "https://acc.240513.xyz")
                        PkgStore.shared.autoCleanIfNeeded()
                        SharedInbox.consume()
                    }
                #endif
            }
            .environmentObject(app)
            .tint(SeasonTheme.palette.accent)
            .onChange(of: scenePhase) { phase in
                if phase == .active { SharedInbox.consume() }
            }
            .onOpenURL { url in
                // 从别的 App「分享 → 爱查查」或「用爱查查打开」进来的文件
                if url.isFileURL {
                    ImportCenter.shared.receive([url])
                } else if url.scheme == "aichacha" {
                    // 分享扩展无 App Group 时，经剪贴板交接后拉起主 App
                    SharedInbox.consume()
                }
            }
        }
    }
}

/// 冷启动时系统通过 App 代理投递文档，交给 ImportCenter 统一收件
final class AppDelegate: NSObject, UIApplicationDelegate {
    func application(_ app: UIApplication,
                     open url: URL,
                     options: [UIApplication.OpenURLOptionsKey: Any] = [:]) -> Bool {
        if url.isFileURL {
            Task { @MainActor in ImportCenter.shared.receive([url]) }
            return true
        }
        if url.scheme == "aichacha" {
            Task { @MainActor in SharedInbox.consume() }
            return true
        }
        return false
    }
}

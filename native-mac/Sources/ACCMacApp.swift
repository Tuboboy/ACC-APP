import SwiftUI
import AppKit

@main
struct ACCMacApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate

    var body: some Scene {
        WindowGroup("爱查查") {
            MacRootView()
                .frame(minWidth: 1000, minHeight: 680)
                .onAppear { delegate.keepAlive() }
        }
        .commands {
            CommandGroup(after: .newItem) {
                Button("刷新页面") { WebBox.shared.reload() }
                    .keyboardShortcut("r", modifiers: .command)
                Button("重新连接线路") { MacNet.shared.probeAll() }
                    .keyboardShortcut("r", modifiers: [.command, .shift])
                Divider()
                Button("在浏览器中打开") {
                    if let u = URL(string: MacNet.shared.base + "/acc.html") {
                        NSWorkspace.shared.open(u)
                    }
                }
                .keyboardShortcut("o", modifiers: [.command, .shift])
            }
        }
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)
        PkgStore.shared.autoCleanIfNeeded()
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }

    func keepAlive() {
        NSApp.activate(ignoringOtherApps: true)
    }
}

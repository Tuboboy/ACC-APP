import SwiftUI
import AppKit

// MARK: - 窗口形态：登录阶段用小窗（像微信），登录成功后再展开成主操作窗口

enum MacWindowTuner {
    private static var last: Bool?

    /// compact = 登录小窗；非 compact = 主操作窗口
    @MainActor
    static func apply(compact: Bool, force: Bool = false) {
        if !force && last == compact { return }
        guard let w = mainWindow() else { return }
        let first = (last == nil)
        last = compact
        w.delegate = MacWindowDelegate.shared
        w.isRestorable = false

        let screen = w.screen ?? NSScreen.main
        let visible = screen?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)

        // 窗口自身不透明，避免透明/材质合成造成的拖影
        w.isOpaque = true
        w.backgroundColor = .white
        w.titlebarAppearsTransparent = false

        if compact {
            let content = NSRect(x: 0, y: 0, width: 400, height: 540)
            let size = w.frameRect(forContentRect: content).size
            w.styleMask.remove(.resizable)
            w.standardWindowButton(.zoomButton)?.isEnabled = false
            w.minSize = size
            w.maxSize = size
            w.title = "爱查查 · 登录"
            let target = NSRect(x: visible.midX - size.width / 2,
                                y: visible.midY - size.height / 2 + 30,
                                width: size.width, height: size.height)
            w.setFrame(target, display: true, animate: !first && !force)
        } else {
            w.styleMask.insert(.resizable)
            w.standardWindowButton(.zoomButton)?.isEnabled = true
            w.minSize = NSSize(width: 1080, height: 700)
            w.maxSize = NSSize(width: 12000, height: 12000)
            w.title = "爱查查"
            let content = NSRect(x: 0, y: 0, width: 1180, height: 780)
            let size = w.frameRect(forContentRect: content).size
            var target = w.frame
            if target.width < size.width || target.height < size.height {
                target = NSRect(x: visible.midX - size.width / 2,
                                y: visible.midY - size.height / 2,
                                width: size.width, height: size.height)
            }
            w.setFrame(target, display: true, animate: !first)
            w.makeKeyAndOrderFront(nil)
        }

        if ProcessInfo.processInfo.arguments.contains("-selftest") {
            logLine("[window] compact=\(compact) frame=\(NSStringFromRect(w.frame))")
        }
    }

    @MainActor
    private static func mainWindow() -> NSWindow? {
        let candidates = NSApp.windows.filter { $0.canBecomeMain }
        if let key = candidates.first(where: { $0.isKeyWindow }) { return key }
        if let visible = candidates.first(where: { $0.isVisible }) { return visible }
        return candidates.first
    }
}

// MARK: - 窗口关闭行为：点左上角关闭只是收起窗口，程序继续在后台运行（像微信）

final class MacWindowDelegate: NSObject, NSWindowDelegate {
    static let shared = MacWindowDelegate()

    func windowShouldClose(_ sender: NSWindow) -> Bool {
        sender.orderOut(nil)
        return false
    }
}

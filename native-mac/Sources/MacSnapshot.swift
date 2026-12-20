import SwiftUI
import AppKit

// MARK: - 离屏截图（调试用）
//
// 屏幕锁屏或无人值守时 GUI 工具拿不到画面，这里直接把窗口的 contentView
// 离屏绘制成 PNG：`open -a 爱查查 --args -shot /tmp/a.png -shotDelay 6`
// 用于验收 UI（登录小窗、主界面、图标弹层），不改变任何业务逻辑。

// MARK: 验收用的强制态开关（只在显式传参时生效）

enum MacDebug {
    private static let args = ProcessInfo.processInfo.arguments

    // 验收开关只在 Debug 构建里生效：Release 包不允许跳过登录或自动登录
    private static var debugBuild: Bool {
        #if DEBUG
        return true
        #else
        return false
        #endif
    }

    /// 跳过登录直接渲染主界面，用于核对主界面配色与布局
    static var forceReady: Bool { debugBuild && args.contains("-forceReady") }
    /// 启动后自动打开「App 图标」弹层，用于核对该弹层是否完整
    static var openIconPicker: Bool { debugBuild && args.contains("-openIcon") }
    /// 启动后自动切到指定左侧栏目（chk / cmp / files / settings / diag）
    static var openSection: String? {
        guard debugBuild, let i = args.firstIndex(of: "-openSection"), i + 1 < args.count else { return nil }
        return args[i + 1]
    }
    /// 验收用：用本机已记住的账号密码自动登录，方便截图真实业务界面
    static var autoLogin: Bool { debugBuild && args.contains("-autoLogin") }
}

enum MacSnapshot {    static var requestedPath: String? {
        let args = ProcessInfo.processInfo.arguments
        guard let i = args.firstIndex(of: "-shot"), i + 1 < args.count else { return nil }
        return args[i + 1]
    }

    private static var delay: Double {
        let args = ProcessInfo.processInfo.arguments
        if let i = args.firstIndex(of: "-shotDelay"), i + 1 < args.count,
           let v = Double(args[i + 1]) { return v }
        return 6
    }

    private static var exitAfter: Bool {
        !ProcessInfo.processInfo.arguments.contains("-shotKeep")
    }

    @MainActor
    static func schedule(window: NSWindow, path: String) {
        // 依次在几个时间点各拍一张（同名加序号），便于看异步加载后的状态
        let shots = [delay, delay + 3, delay + 6]
        for (idx, t) in shots.enumerated() {
            DispatchQueue.main.asyncAfter(deadline: .now() + t) {
                let p = idx == 0 ? path : path.replacingOccurrences(of: ".png", with: "-\(idx).png")
                capture(window: window, to: p)
                if idx == shots.count - 1 && exitAfter {
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { exit(0) }
                }
            }
        }
    }

    @MainActor
    static func capture(window: NSWindow, to path: String) {
        captureOne(window: window, to: path)
        // 弹层（sheet / 独立面板）是另外的窗口，一并拍下来
        let others = NSApp.windows.filter { $0 !== window && $0.isVisible && $0.contentView != nil }
        for (i, w) in others.enumerated() {
            captureOne(window: w, to: path.replacingOccurrences(of: ".png", with: "-win\(i + 1).png"))
        }
    }

    @MainActor
    private static func captureOne(window: NSWindow, to path: String) {
        guard let view = window.contentView else { return }
        // 让 SwiftUI 先把这一帧排好
        view.layoutSubtreeIfNeeded()
        view.displayIfNeeded()
        let bounds = view.bounds
        guard bounds.width > 1, bounds.height > 1,
              let rep = view.bitmapImageRepForCachingDisplay(in: bounds) else {
            logLine("[shot] no rep")
            return
        }
        view.cacheDisplay(in: bounds, to: rep)
        guard let data = rep.representation(using: .png, properties: [:]) else { return }
        try? data.write(to: URL(fileURLWithPath: path))
        logLine("[shot] wrote \(path) \(Int(rep.pixelsWide))x\(Int(rep.pixelsHigh))")
    }
}

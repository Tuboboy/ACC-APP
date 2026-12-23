import SwiftUI
import AppKit

// MARK: - 自绘壳窗口
//
// SwiftUI 的 sheet / 导航会在弹层出现时把标题写进主窗口，哪怕标题栏设了隐藏，
// 写入的那一帧仍可能被画出来（切页面时闪一下「爱查查」）。这里在 setTitle 的瞬间
// 立刻把标题栏状态压回去，把闪字窗口压到 0。

final class MacShellWindow: NSWindow {
    /// 标题栏里永远不要出现文字。
    ///
    /// 切左侧菜单时 SwiftUI 会把当前页面的导航标题写进主窗口（`w.title = ...`），
    /// 那一帧 AppKit 就在红绿灯右边画出一行字 —— 界面上看到的就是一闪而过的「爱查查」。
    /// 之前只是在 didSet 里把 titleVisibility 压回 hidden，画字那一帧已经发生了；
    /// 现在直接把标题钉成空串、可见性钉成 hidden，从根上不给它画的机会。
    override var title: String {
        get { super.title }
        set {
            if !newValue.isEmpty {
                #if DEBUG
                logLine("[title] 拦截写回：\(newValue)")
                #endif
            }
            if !super.title.isEmpty { super.title = "" }
            super.titleVisibility = .hidden
        }
    }

    override var titleVisibility: NSWindow.TitleVisibility {
        get { .hidden }
        set {
            #if DEBUG
            if newValue != .hidden { logLine("[title] 拦截标题栏可见性：\(newValue.rawValue)") }
            #endif
            super.titleVisibility = .hidden
        }
    }

    override func makeKeyAndOrderFront(_ sender: Any?) {
        super.makeKeyAndOrderFront(sender)
        super.title = ""
        super.titleVisibility = .hidden
        titlebarAppearsTransparent = true
    }
}

// MARK: - 窗口形态：登录阶段用小窗（像微信），登录成功后再展开成主操作窗口

enum MacWindowTuner {
    private static var last: Bool?

    /// 当前是否处于登录小窗形态（登录窗尺寸锁死，不允许拖拽缩放）
    static var isCompact: Bool { last == true }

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
        // 无边框自绘：标题栏透明 + 内容铺满 + 系统红绿灯隐藏，窗顶由 MacChromeBar 画
        w.styleMask.insert(.fullSizeContentView)
        w.titlebarAppearsTransparent = true
        w.titleVisibility = .hidden
        w.titlebarSeparatorStyle = .none
        for b in [NSWindow.ButtonType.closeButton, .miniaturizeButton, .zoomButton] {
            w.standardWindowButton(b)?.isHidden = true
        }

        if compact {
            // 540 是登录内容的原始高度，再加一条自绘窗顶，否则标题和输入框会被压掉
            let content = NSRect(x: 0, y: 0, width: 400, height: 540 + MacChrome.height)
            let size = w.frameRect(forContentRect: content).size
            w.styleMask.remove(.resizable)
            w.standardWindowButton(.zoomButton)?.isEnabled = false
            w.minSize = size
            w.maxSize = size
            // 双保险：SwiftUI 之后可能把 .resizable 加回来，拖拽时在 delegate 里直接挡掉
            MacWindowDelegate.lockedSize = size
            let target = NSRect(x: visible.midX - size.width / 2,
                                y: visible.midY - size.height / 2 + 30,
                                width: size.width, height: size.height)
            w.setFrame(target, display: true, animate: !first && !force)
        } else {
            MacWindowDelegate.lockedSize = nil
            w.styleMask.insert(.resizable)
            w.standardWindowButton(.zoomButton)?.isEnabled = true
            w.minSize = NSSize(width: 1080, height: 700)
            w.maxSize = NSSize(width: 12000, height: 12000)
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

    /// 弹窗（sheet）会把自己导航栏标题写进主窗口标题，关掉后标题就留在那了——关窗时恢复
    @MainActor
    static func restoreTitle() {
        guard let w = mainWindow() else { return }
        w.titleVisibility = .hidden
        w.titlebarAppearsTransparent = true
    }

    /// 兜底守卫：SwiftUI 随时可能把弹窗标题写回主窗口，1 秒一次把标题压回正确值
    @MainActor
    static func enforceTitle() {
        guard let w = mainWindow() else { return }
        // 只压状态、不写标题：一旦写标题，切页面那一下标题栏会闪出一行「爱查查」。
        // 注意 getter 已经被 MacShellWindow 钉成 .hidden，所以这里必须无条件调 setter。
        w.titleVisibility = .hidden
        if !w.title.isEmpty { w.title = "" }
        if !w.titlebarAppearsTransparent { w.titlebarAppearsTransparent = true }
        if w.titlebarSeparatorStyle != .none { w.titlebarSeparatorStyle = .none }
        for b in [NSWindow.ButtonType.closeButton, .miniaturizeButton, .zoomButton] {
            if let btn = w.standardWindowButton(b), !btn.isHidden { btn.isHidden = true }
        }
        // 登录小窗：每 0.3s 复查一次，防止 SwiftUI 重新放开缩放
        if isCompact, let s = MacWindowDelegate.lockedSize {
            if w.styleMask.contains(.resizable) { w.styleMask.remove(.resizable) }
            if w.minSize != s { w.minSize = s }
            if w.maxSize != s { w.maxSize = s }
        }
    }

    /// SwiftUI 会在弹窗消失后把标题再写回主窗口，单次恢复不够，隔几帧再压回去
    @MainActor
    static func restoreTitleSoon() {
        restoreTitle()
        Task { @MainActor in
            for d in [0.12, 0.35, 0.9] {
                try? await Task.sleep(nanoseconds: UInt64(d * 1_000_000_000))
                restoreTitle()
            }
        }
    }

    /// 跟随皮肤切换系统外观：节日深色皮肤下，系统控件（.secondary 文字、侧栏材质）必须一起变深，
    /// 否则会出现“深底 + 深字”看不清、侧栏还是浅色玻璃的情况。
    @MainActor
    static func applyTheme(dark: Bool) {
        let name: NSAppearance.Name = dark ? .darkAqua : .aqua
        NSApp.appearance = NSAppearance(named: name)
        for w in NSApp.windows { w.appearance = NSAppearance(named: name) }
        if let w = mainWindow() {
            w.backgroundColor = dark ? NSColor(calibratedWhite: 0.10, alpha: 1) : .white
        }
    }

    @MainActor
    static func main() -> NSWindow? { mainWindow() }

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

    /// 非 nil 时窗口尺寸锁死（登录小窗用），拖拽/双击标题栏都不改变大小
    static var lockedSize: NSSize?

    func windowWillResize(_ sender: NSWindow, to frameSize: NSSize) -> NSSize {
        if let locked = MacWindowDelegate.lockedSize { return locked }
        return frameSize
    }

    func windowShouldClose(_ sender: NSWindow) -> Bool {
        sender.orderOut(nil)
        return false
    }
}

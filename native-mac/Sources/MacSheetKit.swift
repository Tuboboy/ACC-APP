import SwiftUI
import AppKit

// MARK: - Mac 二级页（sheet）的统一外观与关闭方式
//
// 三条规矩：
// 1. 不再画右上角「×」——Mac 上退弹层就是 Esc，或者点弹层外面的空白处；
// 2. 弹层窗口的系统标题栏彻底藏掉：SwiftUI 会把页面标题写进 sheet 的标题栏，
//    卡片顶上就会多出一行「账号」加一条空白带，和自绘的头部打架；
// 3. 点弹层外的暗色区域 = 退出，和 Esc 完全等价（顺手补一层很淡的压暗，
//    macOS 原生 sheet 其实不压暗父窗口，压一点才看得出哪些区域可以点）。

@MainActor
enum MacSheetKit {
    private static var timer: Timer?
    private static var keyMonitor: Any?
    private static var clickMonitor: Any?
    private static var backdrops: [ObjectIdentifier: MacSheetBackdrop] = [:]

    static func install() {
        sync()
        // 用 0.3s 的轮询兜底：sheet 由 SwiftUI 内部创建，通知时机不可靠，
        // 轮询一次只遍历十几个窗口，开销可以忽略，但保证样式一定落到每个弹层上
        let t = Timer(timeInterval: 0.3, repeats: true) { _ in
            Task { @MainActor in sync() }
        }
        RunLoop.main.add(t, forMode: .common)
        timer = t

        // Esc：不管焦点在哪，只要当前是弹层就退掉
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            guard event.keyCode == 53 else { return event }
            guard let sheet = NSApp.keyWindow, sheet.sheetParent != nil,
                  isSwiftUISheet(sheet) else { return event }
            close(sheet)
            return nil
        }

        // 点弹层外面退出。
        // 注意：弹层挂着的时候父窗口是被 AppKit 禁用的，鼠标事件到不了任何视图
        // （压在父窗口上的暗色层永远收不到 mouseDown），所以只能在事件分发之前拦。
        clickMonitor = NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { event in
            guard let win = event.window, let sheet = win.attachedSheet, sheet.isVisible,
                  isSwiftUISheet(sheet) else { return event }
            close(sheet)
            return nil
        }
    }

    /// 只接管 SwiftUI 自己画的弹层。
    ///
    /// 系统弹窗（`.alert`，比如「退出登录」确认框）也是挂在窗口上的 sheet，但它由 AppKit 的
    /// NSAlert（NSPanel）画。以前一视同仁地套样式 + 兜底尺寸，结果这个约 420×150 的确认框
    /// 会被 ensureUsableSize 顶成 760×560、铺满整个窗口 —— 用户看到的就是
    /// 「退出提示弹窗突然放大」。系统弹窗一律不动。
    private static func isSwiftUISheet(_ w: NSWindow) -> Bool {
        // 实测：SwiftUI 的 .alert 在 macOS 上是 _NSAlertPanel（NSPanel 子类，内容是 _NSAlertContentView），
        // 而 SwiftUI 的 .sheet 是普通 NSWindow。只看 NSPanel / 类名就能准确区分。
        if w is NSPanel { return false }
        let cls = String(describing: type(of: w))
        if cls.contains("Alert") || cls.contains("Panel") { return false }
        guard let root = w.contentView else { return false }
        if String(describing: type(of: root)).contains("Alert") { return false }
        return containsHostingView(root)
    }

    private static func containsHostingView(_ v: NSView) -> Bool {
        if String(describing: type(of: v)).contains("Hosting") { return true }
        return v.subviews.contains { containsHostingView($0) }
    }

    /// 关掉某个弹层：先让 SwiftUI 走自己的 dismiss（绑定会同步），
    /// 万一没人接（比如内容里吞了 cancel），再用 AppKit 直关兜底
    static func close(_ sheet: NSWindow) {
        guard let parent = sheet.sheetParent else { return }
        if sheet.isKeyWindow {
            NSApp.sendAction(#selector(NSResponder.cancelOperation(_:)), to: nil, from: nil)
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) {
            if sheet.isVisible {
                parent.endSheet(sheet, returnCode: .cancel)
            }
        }
    }

    private static func sync() {
        var alive: Set<ObjectIdentifier> = []

        for w in NSApp.windows {
            guard let parent = w.sheetParent, w.isVisible else { continue }
            // 系统 alert 不套样式、也不兜尺寸（否则确认框会被放大，见 isSwiftUISheet 注释）
            guard isSwiftUISheet(w) else { continue }
            styleSheet(w)
            alive.insert(ObjectIdentifier(parent))
            installBackdrop(on: parent)
        }

        // 弹层收起后，父窗口上的压暗层要跟着撤掉，不然主界面点不动
        for (id, view) in backdrops where !alive.contains(id) {
            view.removeFromSuperview()
            backdrops[id] = nil
        }
    }

    private static func styleSheet(_ w: NSWindow) {
        // 标题栏透明 + 文字隐藏：卡片顶端不再出现页面标题和那条空白
        w.titlebarAppearsTransparent = true
        w.titleVisibility = .hidden
        w.titlebarSeparatorStyle = .none
        w.styleMask.insert(.fullSizeContentView)
        w.isMovableByWindowBackground = false
        // 弹层不需要红绿灯（万一以后给了标准按钮）
        for b in [NSWindow.ButtonType.closeButton, .miniaturizeButton, .zoomButton] {
            w.standardWindowButton(b)?.isHidden = true
        }
        ensureUsableSize(w)
    }

    /// 兜底尺寸。
    ///
    /// macOS 的 sheet 完全按内容固有尺寸来定窗口，而 `List` / `ScrollView` 没有固有高度，
    /// 于是任何「纯列表」二级页（附表选表、报告核对选表、核查历史详情、参数页…）
    /// 都会被压成一条 80pt 左右的空白，只剩底部两个按钮。
    /// 这里统一兜一个能用的尺寸：只在明显塌掉的时候补，本来就有尺寸的弹层不动。
    private static func ensureUsableSize(_ w: NSWindow) {
        let f: NSRect = w.frame
        guard f.height < 160, let parent: NSWindow = w.sheetParent else { return }
        let width: CGFloat = max(f.width, 760)
        let height: CGFloat = 560
        let pf: NSRect = parent.frame
        let origin = NSPoint(x: pf.midX - width / 2.0, y: pf.midY - height / 2.0)
        let rect = NSRect(origin: origin, size: NSSize(width: width, height: height))
        w.setFrame(rect, display: true)
    }


    private static func installBackdrop(on parent: NSWindow) {
        let id = ObjectIdentifier(parent)
        if backdrops[id] != nil { return }
        guard let host = parent.contentView else { return }
        let v = MacSheetBackdrop(frame: host.bounds)
        v.autoresizingMask = [.width, .height]
        host.addSubview(v)
        backdrops[id] = v
    }
}

/// 弹层外的压暗层：整块都是点击区，点一下等于按 Esc
final class MacSheetBackdrop: NSView {
    override var isFlipped: Bool { true }

    override func draw(_ dirtyRect: NSRect) {
        // 很淡：能看出「这里可以点」但不抢内容。深色皮肤下自动跟着变重
        NSColor.black.withAlphaComponent(0.14).setFill()
        dirtyRect.fill()
    }

    override func hitTest(_ point: NSPoint) -> NSView? { self }

    override func mouseDown(with event: NSEvent) {
        if let sheet = window?.attachedSheet {
            MacSheetKit.close(sheet)
        }
    }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

import SwiftUI
import AppKit

// MARK: - Mac 版入口（与 iOS build 19 同一套 AppModel / WebController / 原生模块）
//
// 窗口不再交给 SwiftUI 的 WindowGroup：它的建窗时机受「窗口状态恢复」影响，
// 启动时偶发不建窗 / 卡在 AppleEvent 回放里。这里自己建一个 NSWindow，
// 单窗口应用反而更可控：尺寸、标题、关闭行为都由我们决定。

@MainActor
enum MacRuntime {
    static let app = AppModel()
}

@main
struct ACCMacApp: App {
    @NSApplicationDelegateAdaptor(MacAppDelegate.self) private var delegate

    var body: some Scene {
        // 主窗口由 MacAppDelegate 自己创建；这里只留一个空设置面板占位
        Settings { EmptyView() }
            .commands {
                CommandGroup(replacing: .newItem) {}
                CommandGroup(replacing: .appSettings) {}
            }
    }
}

/// 通过 Finder「用爱查查打开」进来的文档：交给 ImportCenter 统一收件
final class MacAppDelegate: NSObject, NSApplicationDelegate {
    func applicationWillFinishLaunching(_ notification: Notification) {
        logLine("[launch] willFinish args=\(ProcessInfo.processInfo.arguments.dropFirst().joined(separator: " "))")
        AccKeychain.prefetch(["pwd"])
    }

    private var window: NSWindow?
    private var titleTimer: Timer?

    @MainActor
    func applicationDidFinishLaunching(_ notification: Notification) {
        let app = MacRuntime.app

        // 先把 Dock 图标换成用户上次选的那套，再建窗，避免启动瞬间图标和设置里显示的不一样
        let savedIcon = AppIconChoice(rawValue: UserDefaults.standard.string(forKey: "acc.appIconChoice") ?? "") ?? .light
        AppIconChoice.applyOnMac(savedIcon)

        #if DEBUG
        // 核对图标形状：把四套并排导出后退出
        if ProcessInfo.processInfo.arguments.contains("-iconDump") {
            MacAppIcon.dumpPreview(to: "/tmp/icon_dump.png")
            NSApp.terminate(nil)
            return
        }
        #endif

        let root = MacRoot()
            .environmentObject(app)
            .tint(Color(red: 0.12, green: 0.42, blue: 0.92))
            .frame(minWidth: 400, minHeight: 540)
            .onAppear {
                logLine("[app] onAppear phase=\(String(describing: app.phase)) selftest=\(ProcessInfo.processInfo.arguments.contains("-selftest"))")
                if app.phase == .probing && !MacDebug.forceReady { app.start() }
                if MacDebug.forceReady { app.phase = .ready }
                if MacDebug.autoLogin {
                    // 验收用：用本机记住的账号自动登录，好在截图里看到真实业务界面
                    DispatchQueue.main.asyncAfter(deadline: .now() + 4) {
                        let acc = UserDefaults.standard.string(forKey: "acc.rememberAccount") ?? app.account
                        let pwd = AccKeychain.get("pwd")
                        if !acc.isEmpty && !pwd.isEmpty {
                            app.account = acc
                            app.login(password: pwd)
                            logLine("[debug] autoLogin as \(acc)")
                        }
                    }
                }
                PkgStore.shared.autoCleanIfNeeded()
                if ProcessInfo.processInfo.arguments.contains("-selftest") {
                    MacSelfTest.run(app)
                }
            }

        let w = MacShellWindow(contentRect: NSRect(x: 0, y: 0, width: 400, height: 578),
                         styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
                         backing: .buffered,
                         defer: false)
        w.contentView = NSHostingView(rootView: root)
        w.delegate = MacWindowDelegate.shared
        w.isReleasedWhenClosed = false
        w.isRestorable = false
        w.title = ""
        w.titlebarAppearsTransparent = true
        w.titleVisibility = .hidden
        w.titlebarSeparatorStyle = .none
        for b in [NSWindow.ButtonType.closeButton, .miniaturizeButton, .zoomButton] {
            w.standardWindowButton(b)?.isHidden = true
        }
        w.backgroundColor = .white
        w.center()
        w.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
        window = w

        // 无边框自绘窗顶的拖动条（SwiftUI 里放 representable 收不到鼠标，只能挂原生视图）
        if let cv = w.contentView {
            let strip = MacDragStripView()
            strip.translatesAutoresizingMaskIntoConstraints = false
            cv.addSubview(strip)
            NSLayoutConstraint.activate([
                strip.topAnchor.constraint(equalTo: cv.topAnchor),
                strip.leadingAnchor.constraint(equalTo: cv.leadingAnchor, constant: 92),
                strip.trailingAnchor.constraint(equalTo: cv.trailingAnchor, constant: -66),
                strip.heightAnchor.constraint(equalToConstant: MacChrome.height)
            ])
        }

        // 二级页（sheet）统一外观 + Esc / 点空白处关闭
        MacSheetKit.install()

        // 标题守卫：弹窗标题会漏到主窗口，定时压回
        titleTimer = Timer.scheduledTimer(withTimeInterval: 0.3, repeats: true) { _ in
            Task { @MainActor in MacWindowTuner.enforceTitle() }
        }

        // 任意弹窗关掉后，把主窗口标题恢复成「爱查查」
        NotificationCenter.default.addObserver(forName: NSWindow.willCloseNotification,
                                               object: nil, queue: .main) { note in
            guard let closed = note.object as? NSWindow else { return }
            Task { @MainActor in
                if closed !== self.window { MacWindowTuner.restoreTitle() }
            }
        }

        logLine("[launch] didFinish windows=\(NSApp.windows.count) frame=\(NSStringFromRect(w.frame))")
        if let shot = MacSnapshot.requestedPath {
            MacSnapshot.schedule(window: w, path: shot)
        }
        if ProcessInfo.processInfo.arguments.contains("-selftest") {
            DispatchQueue.main.asyncAfter(deadline: .now() + 2) {
                logLine("[launch] t+2s windows=\(NSApp.windows.map { NSStringFromRect($0.frame) + " visible=\($0.isVisible)" })")
            }
        }
    }

    func application(_ application: NSApplication, open urls: [URL]) {
        let files = urls.filter { $0.isFileURL }
        guard !files.isEmpty else { return }
        Task { @MainActor in ImportCenter.shared.receive(files) }
    }

    /// 关掉窗口不退出程序：后台继续跑，点 Dock 图标再回来
    /// 彻底关掉窗口状态恢复：恢复旧窗口会让启动卡在 AppleEvent 里
    func applicationShouldSaveApplicationState(_ sender: NSApplication) -> Bool { false }
    func applicationShouldRestoreApplicationState(_ sender: NSApplication) -> Bool { false }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }

    @MainActor
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        window?.makeKeyAndOrderFront(nil)
        sender.activate(ignoringOtherApps: true)
        return true
    }
}

// MARK: - 启动自检（仅带 -selftest 参数时运行，用于命令行验证线路与登录页）

enum MacSelfTest {
    @MainActor
    static func run(_ app: AppModel) {
        logLine("[selftest] start")
        Task { @MainActor in
            var last = ""
            for i in 0..<80 {
                let p = String(describing: app.phase)
                if p != last {
                    logLine("[selftest] t=\(Double(i) * 0.5)s phase=\(p) base=\(app.base ?? "-") msg=\(app.loginMessage ?? "-")")
                    last = p
                }
                if app.phase == .login || app.phase == .ready { break }
                try? await Task.sleep(nanoseconds: 500_000_000)
            }
            // 登录页阶段：确认站点引擎与原生登录表单都就绪
            if app.phase == .login {
                logLine("[selftest] login page ready; captchaNeeded=\(app.needCaptcha)")
            }
            // -loginprobe：用一个不存在的账号打一次登录，验证隐藏的 WebView 里 JS 登录链路是通的（预期 401）
            if app.phase == .login, ProcessInfo.processInfo.arguments.contains("-loginprobe") {
                app.account = "__probe__"
                app.login(password: "probe")
                for _ in 0..<20 {
                    try? await Task.sleep(nanoseconds: 500_000_000)
                    if app.loginMessage != nil { break }
                }
                logLine("[selftest] loginprobe msg=\(app.loginMessage ?? "-") busy=\(app.loginBusy)")
            }
            logLine("[selftest] done phase=\(String(describing: app.phase))")
            try? await Task.sleep(nanoseconds: 500_000_000)
            exit(0)
        }
    }
}

/// 直接写 stderr：命令行自检时不受 stdout 缓冲影响
func logLine(_ s: String) {
    FileHandle.standardError.write(Data((s + "\n").utf8))
    let path = "/tmp/acc-selftest.log"
    if let fh = FileHandle(forWritingAtPath: path) {
        fh.seekToEndOfFile()
        fh.write(Data((s + "\n").utf8))
        fh.closeFile()
    } else {
        FileManager.default.createFile(atPath: path, contents: Data((s + "\n").utf8))
    }
}

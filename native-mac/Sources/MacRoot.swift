import SwiftUI
import AppKit
import WebKit

// MARK: - Mac 版根视图：登录小窗 → 主操作窗口（左侧栏 + 原生模块，与 iOS build 19 同一套模型与业务视图）

enum MacSection: Int, CaseIterable, Identifiable {
    case chk = 0, cmp = 1, files = 2, settings = 3, diag = 4
    var id: Int { rawValue }

    var title: String {
        switch self {
        case .chk: return "附表核查"
        case .cmp: return "报告核对"
        case .files: return "文件管理"
        case .settings: return "设置"
        case .diag: return "连接诊断"
        }
    }

    var symbol: String {
        switch self {
        case .chk: return "square.stack.3d.up.fill"
        case .cmp: return "doc.text.magnifyingglass"
        case .files: return "folder.fill"
        case .settings: return "gearshape.fill"
        case .diag: return "antenna.radiowaves.left.and.right"
        }
    }
}

struct MacRoot: View {
    @EnvironmentObject private var app: AppModel
    @ObservedObject private var web = WebController.shared
    @ObservedObject private var updates = UpdateCenter.shared
    @ObservedObject private var toast = ToastHub.shared
    @ObservedObject private var preview = PreviewHub.shared
    @ObservedObject private var iconPicker = IconPickerHub.shared

    @State private var section: MacSection? = .chk

    /// -forceLogin：调试开关，强制用小窗显示登录界面，便于核对排版
    private var forceLogin: Bool { ProcessInfo.processInfo.arguments.contains("-forceLogin") }

    var body: some View {
        Group {
            // -forceLogin：临时强制停留在登录小窗，用于核对登录界面排版
            if (app.phase == .ready || MacDebug.forceReady) && !forceLogin {
                readyStage
            } else {
                authStage
            }
        }
        // 无边框自绘：内容要铺到标题栏下面，否则顶部会留一条系统标题栏的空隙
        .ignoresSafeArea(.container, edges: .top)
        .sheet(isPresented: $iconPicker.show) {
            IconPickerSheet()
        }
        .onAppear {
            if MacDebug.forceReady {
                // 验收用：跳过登录直接看主界面
                app.phase = .ready
            } else {
                MacWindowTuner.apply(compact: app.phase != .ready || forceLogin)
            }
            MacWindowTuner.applyTheme(dark: wantsDark)
            // 恢复上次选的 Dock 图标（含默认那套，保证启动图标和设置里显示的一致）
            let saved = AppIconChoice(rawValue: UserDefaults.standard.string(forKey: "acc.appIconChoice") ?? "") ?? .light
            AppIconChoice.applyOnMac(saved)
            if MacDebug.openIconPicker {
                DispatchQueue.main.asyncAfter(deadline: .now() + 2.5) { iconPicker.show = true }
            }
            if let s = MacDebug.openSection {
                let map: [String: MacSection] = ["chk": .chk, "cmp": .cmp, "files": .files,
                                                 "settings": .settings, "diag": .diag]
                if let sec = map[s] {
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) { section = sec }
                }
            }
        }
        .onChange(of: app.theme) { _ in MacWindowTuner.applyTheme(dark: wantsDark) }
        .onChange(of: app.phase) { _ in MacWindowTuner.applyTheme(dark: wantsDark) }
        .onReceive(NotificationCenter.default.publisher(for: SeasonTheme.didChange)) { _ in
            MacWindowTuner.applyTheme(dark: wantsDark)
        }
        .onChange(of: app.phase) { _ in
            // 等这一帧布局落定再改窗口，避免尺寸约束和内容打架
            DispatchQueue.main.async {
                MacWindowTuner.apply(compact: app.phase != .ready || forceLogin)
            }
        }
        .onChange(of: app.tab) { v in
            if let s = MacSection(rawValue: v), section != s { section = s }
        }
        .onChange(of: section) { s in
            guard let s = s else { return }
            if s.rawValue != app.tab { app.select(tab: s.rawValue) }
        }
        .preferredColorScheme(forcedScheme)
    }

    /// 系统外观是否要变深：登录小窗是白底，永远浅色；主界面跟深色皮肤走
    private var wantsDark: Bool { app.phase == .ready && forcedScheme == .dark }

    /// 手动指定优先；跟随系统时，节日深色皮肤要顶掉系统外观，否则深底深字
    private var forcedScheme: ColorScheme? {
        // 节日深色皮肤是整块深底，系统外观必须跟着变深，否则次要文字（.secondary）深底深字看不清
        if SeasonTheme.palette.isDark { return .dark }
        if app.theme == "dark" { return .dark }
        if app.theme == "light" { return .light }
        return nil
    }

    // MARK: 登录阶段（独立小窗）

    private var authStage: some View {
        VStack(spacing: 0) {
            MacChromeBar(branded: false)
            authBody
        }
        .frame(width: 400, height: 540 + MacChrome.height)
        .clipShape(Rectangle())
    }

    private var authBody: some View {
        ZStack {
            Color.white

            // 站点引擎在登录阶段就要工作（登录请求走页面里的 JS），但必须真正隐藏：
            // WKWebView 是独立进程合成层，只调 opacity 不生效，会和原生登录页叠出“重影”
            MacWebHost(visible: false)
                .allowsHitTesting(false)

            // Mac 上不要启动页：连线路的同时直接显示登录窗，只在按钮下方提示连接中
            MacLoginView()

            if app.phase == .failed || app.reconnecting {
                FailView().zIndex(5)
            }
        }
        .frame(width: 400, height: 540)
    }

    // MARK: 主操作界面

    private var readyStage: some View {
        // 窗顶不再单独占一行：整窗只铺一张 ACCBackground（在 readyBody 里），
        // 自绘窗顶（红绿灯 + 刷新）浮在最上层且透明，左侧栏也一直顶到窗口最上边，
        // 这样顶栏和页面是同一张底，没有那条横向接缝。
        ZStack(alignment: .top) {
            readyBody
            MacChromeBar(branded: true,
                         translucent: true,
                         showRefresh: !app.webMode,
                         onRefresh: { web.loadPath("/acc.html") })
                .zIndex(30)
        }
        .frame(minWidth: 1080, minHeight: 700)
        .sheet(item: $preview.item) { it in
            PreviewScreen(item: it)
                .frame(minWidth: 980, minHeight: 720)
        }
    }

    private var readyBody: some View {
        ZStack {
            ACCBackground()

            // 已登录后才真正显示站点引擎；原生模块模式下隐藏，避免站点内容压住原生界面
            MacWebHost(visible: app.webMode)
                .allowsHitTesting(app.webMode)
                .zIndex(app.webMode ? 6 : 0)

            if !app.webMode {
                main.zIndex(1)
            }

            if app.webMode {
                exitWebBar.zIndex(7)
            }

            if let rel = updates.prompt {
                UpdatePromptView(release: rel, bottomInset: 0)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
                    .zIndex(9)
            }

            if let t = toast.text {
                VStack {
                    HStack(spacing: 7) {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.system(size: 13))
                            .foregroundStyle(.green)
                        Text(t).font(.system(size: 13, weight: .medium))
                    }
                    .padding(.horizontal, 14)
                    .frame(height: 36)
                    .background(.regularMaterial, in: Capsule())
                    .overlay(Capsule().strokeBorder(Color.primary.opacity(0.08), lineWidth: 0.5))
                    .padding(.bottom, 28)
                    .frame(maxHeight: .infinity, alignment: .bottom)
                }
                .allowsHitTesting(false)
                .zIndex(20)
            }
        }
    }

    private var main: some View {
        // 不用 NavigationSplitView：它会顺带装一条原生 NSToolbar（隐藏边栏 + 标题），
        // 和「无边框自绘」冲突。这里自己拼左栏 + 内容区，窗顶完全由 MacChromeBar 掌控。
        HStack(spacing: 0) {
            ZStack {
                // 侧栏不再自铺一块灰底：整窗共用同一张 ACCBackground（在 readyBody 里），
                // 这里只压一层薄白纱，左栏比内容浅一档但同色系，和右半边是一整块界面
                Color.white.opacity(0.62)
                // 品牌区固定在 List 外面：以前放在 List 的 Section header 里，
                // 切栏目时 List 重新排版/吸顶会把「爱查查」这行头顶到窗顶闪一下（红绿灯旁闪字）
                VStack(spacing: 0) {
                HStack(spacing: 10) {
                    Text("ACC")
                        .font(.system(size: 12, weight: .heavy, design: .rounded))
                        .foregroundStyle(.white)
                        .frame(width: 30, height: 30)
                        .background(LinearGradient(colors: SeasonTheme.palette.logoStops,
                                                   startPoint: .topLeading, endPoint: .bottomTrailing),
                                    in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous)
                            .strokeBorder(Color.white.opacity(0.45), lineWidth: 0.8))
                    VStack(alignment: .leading, spacing: 1) {
                        Text("爱查查").font(.system(size: 13, weight: .semibold))
                        Text("v\(AppInfo.version)（\(AppInfo.buildName)）")
                            .font(.system(size: 9, design: .monospaced))
                            .foregroundStyle(.secondary)
                    }
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, 14)
                .padding(.top, MacChrome.height + 8)
                .padding(.bottom, 6)

                List(selection: $section) {
                Section("工作") {
                    Label(MacSection.chk.title, systemImage: MacSection.chk.symbol).tag(MacSection.chk)
                    Label(MacSection.cmp.title, systemImage: MacSection.cmp.symbol).tag(MacSection.cmp)
                    Label(MacSection.files.title, systemImage: MacSection.files.symbol).tag(MacSection.files)
                }
                Section("系统") {
                    Label(MacSection.settings.title, systemImage: MacSection.settings.symbol).tag(MacSection.settings)
                    Label(MacSection.diag.title, systemImage: MacSection.diag.symbol).tag(MacSection.diag)
                }
            }
                .listStyle(.sidebar)
                .scrollContentBackground(.hidden)
                .safeAreaInset(edge: .bottom) {
                // 左栏底部：账号与网页版入口
                VStack(alignment: .leading, spacing: 8) {
                    Divider().opacity(0.35)
                    HStack(spacing: 8) {
                        ZStack {
                            Circle().fill(Color.accentColor.opacity(0.14)).frame(width: 26, height: 26)
                            Text(String((app.sessionName.isEmpty ? "客" : app.sessionName).prefix(1)))
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(Color.accentColor)
                        }
                        VStack(alignment: .leading, spacing: 1) {
                            Text(app.sessionName.isEmpty ? "已登录" : app.sessionName)
                                .font(.system(size: 12, weight: .medium))
                                .lineLimit(1)
                            Text(app.role == "admin" ? "管理员" : "普通用户")
                                .font(.system(size: 10))
                                .foregroundStyle(.secondary)
                        }
                        Spacer(minLength: 0)
                    }
                    Button {
                        app.openFullSite()
                    } label: {
                        Label("网页版（完整功能）", systemImage: "safari")
                            .font(.system(size: 11))
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(.secondary)
                }
                    .padding(.horizontal, 12)
                    .padding(.bottom, 10)
                }
                }
            }
            .frame(width: 218)

            // 侧栏与内容之间不再画分隔线：两侧共用一张底，看起来是一整块界面
            detail
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    @ViewBuilder
    private var detail: some View {
        switch section ?? .chk {
        case .chk:
            if app.canChk { ChkView() } else { ModuleLockedView(module: "附表核查") }
        case .cmp:
            if app.canCmp { CmpView() } else { ModuleLockedView(module: "报告核对") }
        case .files:
            NavigationStack { FilesView() }
        case .settings:
            SettingsView()
        case .diag:
            NavigationStack { DiagnosticsView() }
        }
    }

    /// 网页版模式下悬浮的退出按钮
    private var exitWebBar: some View {
        VStack {
            HStack {
                Spacer()
                Button {
                    app.closeWebMode()
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "xmark").font(.system(size: 10, weight: .bold))
                        Text("退出网页版").font(.system(size: 12, weight: .medium))
                    }
                    .padding(.horizontal, 12)
                    .frame(height: 30)
                    .background(.ultraThinMaterial, in: Capsule())
                    .overlay(Capsule().strokeBorder(Color.primary.opacity(0.10), lineWidth: 0.5))
                    .foregroundStyle(.primary)
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 14)
            .padding(.top, 8)
            Spacer()
        }
    }
}

// MARK: - 站点 WebView 的 Mac 宿主（用 isHidden 真正隐藏，避免合成层透出）

struct MacWebHost: NSViewRepresentable {
    var visible: Bool

    func makeNSView(context: Context) -> WKWebView {
        let w = WebController.shared.webView
        w.isHidden = !visible
        return w
    }

    func updateNSView(_ nsView: WKWebView, context: Context) {
        if nsView.isHidden == visible { nsView.isHidden = !visible }
    }
}

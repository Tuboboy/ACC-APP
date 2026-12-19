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

    @State private var section: MacSection? = .chk

    var body: some View {
        Group {
            if app.phase == .ready {
                readyStage
            } else {
                authStage
            }
        }
        .onAppear { MacWindowTuner.apply(compact: app.phase != .ready) }
        .onChange(of: app.phase) { _ in
            // 等这一帧布局落定再改窗口，避免尺寸约束和内容打架
            DispatchQueue.main.async {
                MacWindowTuner.apply(compact: app.phase != .ready)
            }
        }
        .onChange(of: app.tab) { v in
            if let s = MacSection(rawValue: v), section != s { section = s }
        }
        .onChange(of: section) { s in
            guard let s = s else { return }
            if s.rawValue != app.tab { app.select(tab: s.rawValue) }
        }
        .preferredColorScheme(app.theme == "dark" ? .dark : (app.theme == "light" ? .light : nil))
    }

    // MARK: 登录阶段（独立小窗）

    private var authStage: some View {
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
        .clipShape(Rectangle())
    }

    // MARK: 主操作界面

    private var readyStage: some View {
        ZStack {
            Color(nsColor: .systemGroupedBackground)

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
        .frame(minWidth: 1080, minHeight: 700)
        .sheet(item: $preview.item) { it in
            PreviewScreen(item: it)
                .frame(minWidth: 980, minHeight: 720)
        }
    }

    private var main: some View {
        NavigationSplitView {
            List(selection: $section) {
                Section {
                    EmptyView()
                } header: {
                    HStack(spacing: 9) {
                        if let icon = NSImage(named: "AppIcon") ?? NSApp.applicationIconImage {
                            Image(nsImage: icon)
                                .resizable()
                                .scaledToFit()
                                .frame(width: 26, height: 26)
                                .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                        }
                        VStack(alignment: .leading, spacing: 0) {
                            Text("爱查查").font(.system(size: 12, weight: .semibold))
                            Text("v\(AppInfo.version) (\(AppInfo.build))")
                                .font(.system(size: 9, design: .monospaced))
                                .foregroundStyle(.tertiary)
                        }
                    }
                    .padding(.vertical, 2)
                }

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
            .frame(minWidth: 210)
            .safeAreaInset(edge: .bottom) {
                // 左栏底部：账号与网页版入口
                VStack(alignment: .leading, spacing: 8) {
                    Divider().opacity(0.4)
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
        } detail: {
            detail
        }
        .toolbar {
            ToolbarItemGroup(placement: .navigation) {
                Button {
                    web.loadPath("/acc.html")
                } label: {
                    Image(systemName: "arrow.clockwise")
                }
                .help("刷新站点引擎")
            }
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

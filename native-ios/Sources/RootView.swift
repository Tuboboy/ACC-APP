import SwiftUI
import WebKit

struct RootView: View {
    @EnvironmentObject private var app: AppModel
    @ObservedObject private var web = WebController.shared
    @ObservedObject private var updates = UpdateCenter.shared
    @ObservedObject private var preview = PreviewHub.shared
    #if DEBUG
    @State private var adminRepro = false
    @State private var autoRepGen = false
    #endif

    /// 附表核查与报告核对已原生化：网页只在「网页版」模式下显示，平时只当引擎用（保持加载）
    private var showsWeb: Bool {
        app.phase == .ready && app.webMode
    }

    /// 底部 TabBar 占位高度：iOS 26 以下内容区显式让出这段，避免最后一排被导航栏盖住
    private var tabInset: CGFloat {
        guard app.phase == .ready, !app.webMode else { return 0 }
        if #available(iOS 26.0, *) { return 0 }
        return MainTabBar.height
    }

    var body: some View {
        ZStack {
            Color(uiColor: .systemGroupedBackground).ignoresSafeArea()

            WebArea()
                .opacity(showsWeb ? 1 : 0)
                .allowsHitTesting(showsWeb)
                .zIndex(showsWeb ? 6 : 0)

            if app.phase == .ready && !app.webMode {
                TabsHost()
                    .zIndex(1)
            }

            if app.phase == .ready && app.webMode {
                webModeBar.zIndex(7)
            }

            if app.phase == .login {
                LoginView()
                    .transition(.opacity)
                    .zIndex(3)
            }

            if app.loginBusy && app.phase == .login {
                SplashView(caption: "登录中", compact: true)
                    .transition(.opacity)
                    .zIndex(5)
            }

            if app.phase == .probing && !app.reconnecting {
                SplashView()
                    .zIndex(4)
            }

            if app.phase == .loading {
                SplashView(caption: app.loginBusy ? "登录中" : nil)
                    .zIndex(4)
            }

            if app.phase == .failed || app.reconnecting {
                FailView().zIndex(5)
            }

            if app.phase == .ready, let rel = updates.prompt {
                UpdatePromptView(release: rel, bottomInset: tabInset)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
                    .zIndex(9)
            }
        }
        // 浮窗改由 ToastWindowHost 的顶层穿透窗口显示，页面内不再挂一份，避免重复/被 sheet 遮住
        #if DEBUG
        .onAppear { runAdminReproIfNeeded() }
        .sheet(isPresented: $adminRepro) {
            NavigationStack { AdminCenterView() }
                .environmentObject(app)
        }
        .sheet(isPresented: $autoRepGen) {
            NavigationStack { ReportGenView() }
                .environmentObject(app)
        }
        .task {
            guard ProcessInfo.processInfo.arguments.contains("-repAuto") else { return }
            for _ in 0..<90 {
                if app.phase == .ready { break }
                try? await Task.sleep(nanoseconds: 1_000_000_000)
            }
            try? await Task.sleep(nanoseconds: 4_000_000_000)
            autoRepGen = true
        }
        #endif
        .fullScreenCover(item: $preview.item) { it in
            PreviewScreen(item: it)
        }
        .onReceive(NotificationCenter.default.publisher(for: ImportCenter.doneNote)) { _ in
            // 分享进来的文件已落盘，直接带到「文件管理」让用户看到
            app.select(tab: 2)
        }
        .ignoresSafeArea(.keyboard, edges: .bottom)
        .preferredColorScheme(app.theme == "dark" ? .dark : (app.theme == "light" ? .light : nil))
        .animation(.easeOut(duration: 0.2), value: app.phase)
        .animation(.easeOut(duration: 0.2), value: app.tab)
        .animation(.easeOut(duration: 0.22), value: updates.prompt)
    }

    /// 网页版悬浮退出按钮
    private var webModeBar: some View {
        VStack {
            HStack {
                Spacer()
                Button {
                    Haptics.light()
                    app.closeWebMode()
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "xmark")
                            .font(.system(size: 10, weight: .bold))
                        Text("退出网页版")
                            .font(.system(size: 12, weight: .medium))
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
            .padding(.top, 6)
            Spacer()
        }
    }

#if DEBUG
    /// 复现「冷启动后第一次进用户管理被拦」：自动打开→关闭→再打开，打印每一步的真实状态
    private func runAdminReproIfNeeded() {
        let a0 = ProcessInfo.processInfo.arguments
        // -adminSheet：只把用户管理弹层打开并保持，方便截「浮窗压住弹层」
        if a0.contains("-adminSheet") {
            Task { @MainActor in
                var waited = 0.0
                while app.phase != .ready, waited < 30 {
                    try? await Task.sleep(nanoseconds: 200_000_000); waited += 0.2
                }
                adminRepro = true
            }
            return
        }
        guard a0.contains("-adminRepro") else { return }
        Task { @MainActor in
            var waited = 0.0
            while app.phase != .ready, waited < 30 {
                try? await Task.sleep(nanoseconds: 200_000_000); waited += 0.2
            }
            print("[repro] ready phase, name=\(app.sessionName) mem=\(app.sessionPwd.isEmpty ? 0 : app.sessionPwd.count) key=\(AccKeychain.get("pwd").count) cur=\(AdminAPI.current?.name ?? "-") adminReady=\(AdminSession.shared.ready)")
            for round in 1...2 {
                try? await Task.sleep(nanoseconds: round == 1 ? 150_000_000 : 2_500_000_000)
                print("[repro] round \(round) open; adminReady=\(AdminSession.shared.ready)")
                adminRepro = true
                try? await Task.sleep(nanoseconds: 4_000_000_000)
                print("[repro] round \(round) closing; adminReady=\(AdminSession.shared.ready)")
                adminRepro = false
            }
            print("[repro] done; adminReady=\(AdminSession.shared.ready)")
        }
    }
#endif
}

/// 单例 WebView 的宿主
struct WebArea: UIViewRepresentable {
    func makeUIView(context: Context) -> WKWebViewBox {
        WKWebViewBox(webView: WebController.shared.webView)
    }

    func updateUIView(_ uiView: WKWebViewBox, context: Context) {}
}

/// 包一层，避免 SwiftUI 直接持有 WKWebView 时的复用问题
final class WKWebViewBox: UIView {
    private let inner: WKWebView
    init(webView: WKWebView) {
        inner = webView
        super.init(frame: .zero)
        backgroundColor = .systemBackground
        inner.translatesAutoresizingMaskIntoConstraints = false
        addSubview(inner)
        NSLayoutConstraint.activate([
            inner.leadingAnchor.constraint(equalTo: leadingAnchor),
            inner.trailingAnchor.constraint(equalTo: trailingAnchor),
            inner.topAnchor.constraint(equalTo: topAnchor),
            inner.bottomAnchor.constraint(equalTo: bottomAnchor)
        ])
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
}

// MARK: - 底部原生 Tab：附表核查 / 报告核对 / 设置

/// 主页面容器：iOS 26 起用系统原生 TabView（透明玻璃 Tab，内容可滚动到栏下并自动避让）；
/// iOS 26 以下保持原来的自绘底部导航栏。
struct TabsHost: View {
    @EnvironmentObject private var app: AppModel

    var body: some View {
        Group {
            if #available(iOS 26.0, *) {
                nativeTabs
            } else {
                legacyTabs
            }
        }
        #if DEBUG
        .onAppear {
            // -tab N：调试时直接落在指定 Tab 上（3 = 设置）
            let a = ProcessInfo.processInfo.arguments
            if let i = a.firstIndex(of: "-tab"), i + 1 < a.count, let n = Int(a[i + 1]) {
                // 等权限与登录态落定再切，否则会被权限判断挡回
                DispatchQueue.main.asyncAfter(deadline: .now() + 2.0) { app.select(tab: n) }
            }
            if a.contains("-toast") {
                DispatchQueue.main.asyncAfter(deadline: .now() + 3.0) { ToastHub.shared.show("已刷新") }
            }
        }
        #endif
    }

    @available(iOS 26.0, *)
    @ViewBuilder
    private var nativeTabs: some View {
        #if compiler(>=6.2)
        // 不让 Tab 栏随滚动收起/展开：栏的高度一变，列表的安全区跟着变，
        // 从二级页返回时列表会被重新夹紧（表现为内容整体上滑、最后一排被栏盖住）
        systemTabs.tabBarMinimizeBehavior(.never)
        #else
        systemTabs
        #endif
    }

    /// Tab 选择走 AppModel.select：没权限的模块点了给出提示，不切过去
    private var tabSelection: Binding<Int> {
        Binding(get: { app.tab }, set: { app.select(tab: $0) })
    }

    @available(iOS 26.0, *)
    private var systemTabs: some View {
        TabView(selection: tabSelection) {
            Tab("附表核查", systemImage: "square.stack.3d.up.fill", value: 0) {
                ChkView()
            }
            Tab("报告核对", systemImage: "doc.text.magnifyingglass", value: 1) {
                CmpView()
            }
            Tab("文件管理", systemImage: "folder.fill", value: 2) {
                NavigationStack { FilesView() }
            }
            Tab("设置", systemImage: "gearshape.fill", value: 3) {
                SettingsView()
            }
        }
    }

    private var legacyTabs: some View {
        ZStack {
            if app.tab == 0 {
                ChkView()
                    .padding(.bottom, MainTabBar.height)
                    .transition(.opacity)
            }
            if app.tab == 1 {
                CmpView()
                    .padding(.bottom, MainTabBar.height)
                    .transition(.opacity)
            }
            if app.tab == 2 {
                NavigationStack { FilesView() }
                    .padding(.bottom, MainTabBar.height)
                    .transition(.opacity)
            }
            if app.tab == 3 {
                SettingsView()
                    .padding(.bottom, MainTabBar.height)
                    .transition(.opacity)
            }

            VStack(spacing: 0) {
                Spacer(minLength: 0)
                MainTabBar()
            }
        }
    }
}

struct MainTabBar: View {
    @EnvironmentObject private var app: AppModel

    /// 供内容区预留的固定高度（不含底部 Home 指示条区域）
    static let height: CGFloat = 50

    var body: some View {
        HStack(spacing: 2) {
            item(0, "附表核查", "square.stack.3d.up.fill", enabled: app.canChk)
            item(1, "报告核对", "doc.text.magnifyingglass", enabled: app.canCmp)
            item(2, "文件管理", "folder.fill")
            item(3, "设置", "gearshape.fill")
        }
        .padding(.horizontal, 8)
        .frame(maxWidth: .infinity)
        .frame(height: Self.height)
        .background(.bar, ignoresSafeAreaEdges: .bottom)
        .overlay(alignment: .top) {
            Rectangle()
                .fill(Color.primary.opacity(0.08))
                .frame(height: 0.5)
        }
    }

    private func item(_ index: Int, _ title: String, _ symbol: String, enabled: Bool = true) -> some View {
        Button {
            app.select(tab: index)
        } label: {
            VStack(spacing: 4) {
                Image(systemName: symbol)
                    .font(.system(size: 20, weight: .regular))
                    .frame(height: 22)
                Text(title)
                    .font(.system(size: 10, weight: .medium))
            }
            .frame(maxWidth: .infinity)
            .foregroundStyle(app.tab == index ? Color.accentColor
                             : (enabled ? Color.secondary : Color.secondary.opacity(0.45)))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

// MARK: - 全线路不通

struct FailView: View {
    @EnvironmentObject private var app: AppModel
    @ObservedObject private var net = NetworkMonitor.shared

    var body: some View {
        ZStack {
            LinearGradient(colors: [Color(red: 0.97, green: 0.98, blue: 1.0), Color.white],
                           startPoint: .top, endPoint: .bottom)
                .ignoresSafeArea()

            VStack(spacing: 18) {
                Image(systemName: net.online ? "wifi.exclamationmark" : "airplane")
                    .font(.system(size: 40, weight: .light))
                    .foregroundStyle(net.online ? AnyShapeStyle(.secondary) : AnyShapeStyle(Color(red: 0.80, green: 0.30, blue: 0.25)))

                VStack(spacing: 6) {
                    Text(net.online ? "连不上核查服务" : "当前没有网络")
                        .font(.system(size: 19, weight: .semibold))
                    Text(net.online ? (app.failReason ?? "请检查网络后重试")
                                    : "已开启飞行模式或未联网，恢复网络后会自动重连")
                        .font(.system(size: 13))
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 28)
                }

                VStack(spacing: 10) {
                    Button {
                        Haptics.medium()
                        app.retry()
                    } label: {
                        HStack(spacing: 8) {
                            if app.reconnecting {
                                ProgressView().tint(.white).scaleEffect(0.8)
                                Text("正在重新连接…")
                            } else {
                                Text("重新连接")
                            }
                        }
                        .font(.system(size: 15, weight: .semibold))
                        .padding(.horizontal, 22)
                        .frame(height: 44)
                        .background(Color.accentColor, in: Capsule())
                        .foregroundStyle(.white)
                    }
                    .buttonStyle(.plain)
                    .disabled(app.reconnecting)

                    Text("线路由 App 自动优选，无需手动选择")
                        .font(.system(size: 11))
                        .foregroundStyle(.tertiary)
                }
            }
            .padding(.horizontal, 12)
        }
    }
}

// MARK: - 启动 / 登录转场（品牌启动页，不再出现空白）

/// 纯启动画面：只有 LOGO 与名称，不放任何加载文案/转圈
struct SplashView: View {
    var caption: String? = nil
    var compact: Bool = false
    @ObservedObject private var net = NetworkMonitor.shared

    private let blue = Color(red: 0.12, green: 0.37, blue: 0.85)

    var body: some View {
        ZStack {
            LinearGradient(colors: [Color(red: 0.97, green: 0.98, blue: 1.0), Color.white],
                           startPoint: .top, endPoint: .bottom)
                .ignoresSafeArea()
            Circle()
                .fill(Color(red: 0.35, green: 0.60, blue: 1.0).opacity(0.13))
                .frame(width: 360, height: 360)
                .blur(radius: 90)
                .offset(x: -120, y: 260)
                .ignoresSafeArea()

            VStack(spacing: compact ? 18 : 22) {
                Group {
                    if let img = UIImage(named: "LaunchMark") {
                        Image(uiImage: img)
                            .resizable()
                            .scaledToFit()
                    } else {
                        RoundedRectangle(cornerRadius: 18, style: .continuous)
                            .fill(LinearGradient(colors: [Color(red: 0.30, green: 0.56, blue: 0.95), blue],
                                                 startPoint: .topLeading, endPoint: .bottomTrailing))
                            .overlay(Text("爱查查").font(.system(size: 22, weight: .bold)).foregroundStyle(.white))
                    }
                }
                .frame(width: compact ? 150 : 200)

                if !compact {
                    Text("爱查查")
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundStyle(Color(red: 0.16, green: 0.20, blue: 0.28))
                        .padding(.top, -4)
                }

                if let caption = caption {
                    HStack(spacing: 9) {
                        ProgressView()
                            .tint(blue)
                            .scaleEffect(0.85)
                        Text(caption)
                            .font(.system(size: 13, weight: .medium))
                            .foregroundStyle(Color(red: 0.36, green: 0.41, blue: 0.50))
                    }
                    .padding(.horizontal, 16)
                    .frame(height: 38)
                    .background(Color.white.opacity(0.85), in: Capsule())
                    .overlay(Capsule().strokeBorder(Color(red: 0.86, green: 0.90, blue: 0.98), lineWidth: 0.8))
                }
            }
            .padding(.horizontal, 24)
        }
        .overlay(alignment: .bottom) {
            HStack(spacing: 6) {
                Image(systemName: "network")
                    .font(.system(size: 11, weight: .semibold))
                Text("IPv6")
                    .font(.system(size: 12, weight: .semibold, design: .monospaced))
            }
            .foregroundStyle(net.hasIPv6 ? blue : Color(red: 0.62, green: 0.66, blue: 0.72))
            .padding(.horizontal, 12)
            .frame(height: 26)
            .background(Color.white.opacity(0.75), in: Capsule())
            .overlay(Capsule().strokeBorder(Color(red: 0.86, green: 0.90, blue: 0.98), lineWidth: 0.8))
            .padding(.bottom, 34)
        }
    }
}

// MARK: - 骨架屏

struct SkeletonView: View {
    @State private var shimmer = false

    var body: some View {
        ZStack {
            Color(uiColor: .systemGroupedBackground)
            VStack(spacing: 14) {
                block(height: 44, radius: 22)
                    .padding(.top, 6)
                ForEach(0..<3, id: \.self) { i in
                    VStack(alignment: .leading, spacing: 12) {
                        block(width: 140, height: 18, radius: 9)
                        block(height: 12, radius: 6)
                        block(width: 220, height: 12, radius: 6)
                        if i == 0 {
                            block(height: 96, radius: 14)
                                .padding(.top, 4)
                        } else {
                            block(height: 46, radius: 12)
                        }
                    }
                    .padding(16)
                    .background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 20))
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 16)
            .opacity(shimmer ? 0.55 : 0.95)
            .animation(.easeInOut(duration: 0.9).repeatForever(autoreverses: true), value: shimmer)
            .onAppear { shimmer = true }
        }
        .ignoresSafeArea(edges: .bottom)
    }

    private func block(width: CGFloat? = nil, height: CGFloat, radius: CGFloat) -> some View {
        RoundedRectangle(cornerRadius: radius)
            .fill(Color.primary.opacity(0.08))
            .frame(width: width, height: height)
            .frame(maxWidth: width == nil ? .infinity : nil, alignment: .leading)
    }
}

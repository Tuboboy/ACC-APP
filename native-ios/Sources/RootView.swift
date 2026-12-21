import SwiftUI
import WebKit

struct RootView: View {
    @EnvironmentObject private var app: AppModel
    @ObservedObject private var season = SeasonStore.shared
    @ObservedObject private var web = WebController.shared
    @ObservedObject private var updates = UpdateCenter.shared
    @ObservedObject private var preview = PreviewHub.shared
    @ObservedObject private var iconPicker = IconPickerHub.shared
    #if DEBUG
    @State private var adminRepro = false
    @State private var autoRepGen = false
    @State private var debugAbout = false
    #endif

    /// 附表核查与报告核对已原生化：网页只在「网页版」模式下显示，平时只当引擎用（保持加载）
    private var showsWeb: Bool {
        app.phase == .ready && app.webMode
    }

    /// 状态栏磨砂条：iOS 26 交给系统自带的滚动边缘效果；26 以下自己补一条
    /// DEBUG 下 `-forceScrim` 可在 26/27 上强制显示，方便截图核对 iOS 16 的样子
    private var scrimVisible: Bool {
        guard app.phase == .ready, !app.webMode else { return false }
        if #available(iOS 26.0, *) {
            #if DEBUG
            return ProcessInfo.processInfo.arguments.contains("-forceScrim")
            #else
            return false
            #endif
        }
        return true
    }

    /// 底部 TabBar 占位高度：iOS 26 以下内容区显式让出这段，避免最后一排被导航栏盖住
    private var tabInset: CGFloat {
        guard app.phase == .ready, !app.webMode else { return 0 }
        if #available(iOS 26.0, *) { return 0 }
        return MainTabBar.height
    }

    var body: some View {
        ZStack {
            ACCBackground()

            WebArea()
                .opacity(showsWeb ? 1 : 0)
                .allowsHitTesting(showsWeb)
                .zIndex(showsWeb ? 6 : 0)

            if app.phase == .ready && !app.webMode {
                TabsHost()
                    .id(season.tick)   // 换皮肤时整棵界面重建，颜色才会真的换掉
                    .zIndex(1)
            }

            // iOS 16–25 没有 iOS 26 的滚动边缘自动模糊：卡片页往下滚时标题会顶进状态栏，
            // 和时间、电量叠在一起。这里在状态栏高度补一层磨砂，26 上不渲染，观感保持原样。
            if scrimVisible {
                TopStatusScrim().zIndex(2)
            }

            if app.phase == .ready && app.webMode {
                webModeBar.zIndex(7)
            }

            if app.phase == .login && !app.loginBusy {
                LoginView()
                    .id(season.tick)
                    .transition(.opacity)
                    .zIndex(3)
            }

            if app.loginBusy && app.phase == .login {
                SplashView(caption: "登录中", compact: true)
                    .transition(.opacity)
                    .zIndex(5)
            }

            if app.showsSplash {
                SplashView(caption: app.loginBusy ? "登录中" : nil)
                    .id("acc-splash")          // 固定身份：probing → loading 不重建
                    .transition(.opacity.animation(.easeInOut(duration: 0.45)))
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

            #if DEBUG
            // 截启动页用：-holdSplash 让启动页一直停在最上层
            if ProcessInfo.processInfo.arguments.contains("-holdSplash") {
                SplashView()
                    .zIndex(20)
            }
            #endif
        }
        // 浮窗改由 ToastWindowHost 的顶层穿透窗口显示，页面内不再挂一份，避免重复/被 sheet 遮住
        #if DEBUG
        .onAppear {
            runAdminReproIfNeeded()
            // 截「关于」页用：-about（交给设置页那条真实入口打开，和线上一致）
        }
        .sheet(isPresented: $debugAbout) {
            AccNavStack { AboutView() }
                .environmentObject(app)
                .accUnifiedSheet()
        }
        .sheet(isPresented: $adminRepro) {
            AccNavStack { AdminCenterView() }
                .environmentObject(app)
                .accUnifiedSheet()
        }
        .sheet(isPresented: $autoRepGen) {
            CardSheet { ReportGenView().environmentObject(app) }
        }
        .task {
            #if DEBUG
            // 截「切换皮肤是否实时生效」用：-switchPlan=normal@3,spring@8,normal@13
            let argv = ProcessInfo.processInfo.arguments
            if let plan = argv.first(where: { $0.hasPrefix("-switchPlan=") })?
                .split(separator: "=").last {
                var clock = 0.0
                for step in plan.split(separator: ",") {
                    let parts = step.split(separator: "@")
                    guard parts.count == 2,
                          let to = SeasonOverride(rawValue: String(parts[0])),
                          let at = Double(parts[1]) else { continue }
                    try? await Task.sleep(nanoseconds: UInt64(max(0, at - clock) * 1_000_000_000))
                    clock = at
                    SeasonOverride.set(to)
                    SeasonStore.shared.refresh()
                    NotificationCenter.default.post(name: SeasonTheme.didChange, object: nil)
                }
            }
            #endif
        }
        .task {
            // -repOpen 只把生成页打开看排版，不自动生成
            guard ProcessInfo.processInfo.arguments.contains("-repAuto")
                    || ProcessInfo.processInfo.arguments.contains("-repOpen") else { return }
            for _ in 0..<90 {
                if app.phase == .ready { break }
                try? await Task.sleep(nanoseconds: 1_000_000_000)
            }
            try? await Task.sleep(nanoseconds: 4_000_000_000)
            autoRepGen = true
        }
        #endif
        .sheet(isPresented: $iconPicker.show) {
            SheetHost { AppIconPickerView() }
                .accDetents([.large])
                .accDragIndicator()
        }
        .fullScreenCover(item: $preview.item) { it in
            PreviewScreen(item: it)
        }
        .onReceive(NotificationCenter.default.publisher(for: ImportCenter.doneNote)) { _ in
            // 分享进来的文件已落盘，直接带到「文件管理」让用户看到
            app.select(tab: 2)
        }
        .ignoresSafeArea(.keyboard, edges: .bottom)
        .tint(SeasonTheme.palette.accent)
        .onReceive(NotificationCenter.default.publisher(for: SeasonTheme.didChange)) { _ in
            season.refresh()
            // 皮肤换了，桌面图标跟着换（用户手动挑过专业配色则不动）
            AppIconChoice.syncWithSeason()
        }
        .preferredColorScheme(SeasonTheme.palette.isDark ? .dark
                              : (app.theme == "dark" ? .dark : (app.theme == "light" ? .light : nil)))
        .animation(.easeInOut(duration: 0.35), value: app.phase)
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
                    .background {
                        if #available(iOS 26.0, *) {
                            Capsule().fill(.ultraThinMaterial)
                        } else {
                            Capsule().fill(ACCTheme.card(0.92))
                        }
                    }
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

    /// DEBUG：-legacyTabs 可在 iOS 26/27 上强制走 26 以下的自绘底栏，用来核对 iOS 16 的观感
    private var forceLegacy: Bool {
        #if DEBUG
        ProcessInfo.processInfo.arguments.contains("-legacyTabs")
        #else
        false
        #endif
    }

    var body: some View {
        Group {
            if #available(iOS 26.0, *), !forceLegacy {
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
                AccNavStack { FilesView() }
            }
            Tab("设置", systemImage: "gearshape.fill", value: 3) {
                SettingsView()
            }
        }
    }

    private var legacyTabs: some View {
        ZStack {
            if app.tab == 0 {
                ChkView().transition(.opacity)
            }
            if app.tab == 1 {
                CmpView().transition(.opacity)
            }
            if app.tab == 2 {
                AccNavStack { FilesView() }.transition(.opacity)
            }
            if app.tab == 3 {
                SettingsView().transition(.opacity)
            }

            // iOS 16–25：内容不再给底栏让高度（各页滚动内容自己留了底部内边距），
            // 所以能一直滚到卡片后面，不会在卡片上沿被切一刀；卡片本身不透明，挡住背后的内容
            VStack(spacing: 0) {
                Spacer(minLength: 0)
                MainTabBar()
            }
        }
    }
}

/// 状态栏高度（取当前 key window 的安全区，旋转后重新读一次）
private enum WindowSafeArea {
    static var top: CGFloat {
        #if os(iOS)
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        let win = scenes.flatMap { $0.windows }.first { $0.isKeyWindow } ?? scenes.first?.windows.first
        return win?.safeAreaInsets.top ?? 47
        #else
        return 0
        #endif
    }

    static var bottom: CGFloat {
        #if os(iOS)
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        let win = scenes.flatMap { $0.windows }.first { $0.isKeyWindow } ?? scenes.first?.windows.first
        return win?.safeAreaInsets.bottom ?? 34
        #else
        return 0
        #endif
    }
}

/// 顶部状态栏磨砂条：只在 iOS 26 以下使用
struct TopStatusScrim: View {
    @State private var height: CGFloat = WindowSafeArea.top

    var body: some View {
        #if os(iOS)
        Rectangle()
            .fill(.ultraThinMaterial)
            .frame(height: height)
            .overlay(alignment: .top) {
                #if DEBUG
                if ProcessInfo.processInfo.arguments.contains("-scrimTint") {
                    Rectangle().fill(Color.red.opacity(0.35))
                }
                #endif
            }
            // 底部渐隐，避免内容滚到条下沿时出现硬边
            .mask(LinearGradient(stops: [
                .init(color: .black, location: 0),
                .init(color: .black, location: 0.78),
                .init(color: .clear, location: 1)
            ], startPoint: .top, endPoint: .bottom))
            .frame(maxHeight: .infinity, alignment: .top)
            // 视图坐标系从安全区顶部起算，往上挪一个状态栏高度才是屏幕物理顶端
            .offset(y: -height)
            .allowsHitTesting(false)
            .onReceive(NotificationCenter.default.publisher(for: UIDevice.orientationDidChangeNotification)) { _ in
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) {
                    height = WindowSafeArea.top
                }
            }
        #else
        EmptyView()
        #endif
    }
}

// MARK: - 底部导航（iOS 26 以下自绘）

/// 底栏阴影：极轻的一层，够把白卡和内容分开，又不会在栏下糊出一块暗斑
private struct TabBarShadow: ViewModifier {
    func body(content: Content) -> some View {
        content.shadow(color: .black.opacity(0.05), radius: 8, y: 3)
    }
}

struct MainTabBar: View {
    @EnvironmentObject private var app: AppModel

    /// 供内容区预留的固定高度（不含底部 Home 指示条区域）
    static let height: CGFloat = 82

    var body: some View {
        HStack(spacing: 4) {
            item(0, "附表核查", "square.stack.3d.up.fill", enabled: app.canChk)
            item(1, "报告核对", "doc.text.magnifyingglass", enabled: app.canCmp)
            item(2, "文件管理", "folder.fill")
            item(3, "设置", "gearshape.fill")
        }
        .padding(6)
        .frame(maxWidth: .infinity)
        .frame(height: 64)
        .background {
            // 白卡本体保留、且不透明：内容从卡片后面滚过去会被挡住，
            // 不再像留白那样在卡片上沿切一刀；也不做 iOS 26 那种透明玻璃
            if SeasonTheme.isFestival {
                ZStack {
                    RoundedRectangle(cornerRadius: 24, style: .continuous).fill(Color.black.opacity(0.42))
                    RoundedRectangle(cornerRadius: 24, style: .continuous)
                        .fill(LinearGradient(colors: [ACCTheme.edge(0.30), ACCTheme.edge(0.12)],
                                             startPoint: .topLeading, endPoint: .bottomTrailing))
                }
            } else {
                RoundedRectangle(cornerRadius: 24, style: .continuous)
                    .fill(LinearGradient(colors: [Color.white,
                                                  Color(red: 0.973, green: 0.984, blue: 1.0)],
                                         startPoint: .top, endPoint: .bottom))
            }
        }
        .overlay(RoundedRectangle(cornerRadius: 24, style: .continuous)
            .strokeBorder(ACCTheme.edge(0.45), lineWidth: 1))
        .modifier(TabBarShadow())
        .padding(.horizontal, 16)
        .padding(.bottom, 8)
    }

    private func item(_ index: Int, _ title: String, _ symbol: String, enabled: Bool = true) -> some View {
        Button {
            app.select(tab: index)
        } label: {
            VStack(spacing: 3) {
                Image(systemName: symbol)
                    .font(.system(size: 19, weight: app.tab == index ? .semibold : .regular))
                    .frame(height: 21)
                Text(title)
                    .font(.system(size: 10, weight: .semibold))
            }
            .frame(maxWidth: .infinity)
            .frame(height: 52)
            .background(app.tab == index
                        ? AnyShapeStyle(ACCTheme.brand.opacity(0.12))
                        : AnyShapeStyle(Color.clear),
                        in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            .foregroundStyle(app.tab == index ? ACCTheme.brand
                             : (enabled ? ACCTheme.muted : ACCTheme.muted.opacity(0.45)))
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
            if SeasonTheme.isFestival {
                ACCBackground()
            } else {
                LinearGradient(colors: [Color(red: 0.97, green: 0.98, blue: 1.0), Color.white],
                               startPoint: .top, endPoint: .bottom)
                    .ignoresSafeArea()
            }

            VStack(spacing: 18) {
                Image(systemName: net.online ? "wifi.exclamationmark" : "airplane")
                    .font(.system(size: 40, weight: .light))
                    .foregroundStyle(net.online ? AnyShapeStyle(.secondary) : AnyShapeStyle(Color(red: 0.80, green: 0.30, blue: 0.25)))

                VStack(spacing: 6) {
                    Text(net.online ? "连不上核查服务" : "当前没有网络")
                        .font(.system(size: 19, weight: .semibold))
                        .foregroundStyle(ACCTheme.ink)
                    Text(net.online ? (app.failReason ?? "请检查网络后重试")
                                    : "已开启飞行模式或未联网，恢复网络后会自动重连")
                        .font(.system(size: 13))
                        .foregroundStyle(ACCTheme.muted)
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
                        .foregroundStyle(ACCTheme.muted.opacity(0.7))
                }
            }
            .padding(.horizontal, 12)
        }
    }
}

// MARK: - 启动 / 登录转场（品牌启动页）

struct SplashView: View {
    var caption: String? = nil
    var compact: Bool = false
    @ObservedObject private var net = NetworkMonitor.shared

    private let blue = Color(red: 0.12, green: 0.37, blue: 0.85)

    /// 节日启动页：日期自动命中，或设置里手动锁定了圣诞 / 春节；
    /// 开关关掉、或锁了「常规」时走原来的浅色品牌页。
    private var festival: FestivalTheme? {
        #if DEBUG
        // 截图/回归用：-festival=spring|xmas|normal 直接指定，优先级最高
        if let a = ProcessInfo.processInfo.arguments.first(where: { $0.hasPrefix("-festival=") }) {
            switch a.replacingOccurrences(of: "-festival=", with: "") {
            case "spring": return .spring
            case "xmas":   return .christmas
            case "normal": return nil
            default: break
            }
        }
        #endif
        let enabled = (UserDefaults.standard.object(forKey: FestivalSplashSetting.key) as? Bool) ?? true
        guard enabled else { return nil }
        let raw = UserDefaults.standard.string(forKey: SeasonOverride.key) ?? ""
        // 服务端全站开关（site.fx）关掉的节日不再出节日启动页，与网页 v1.9.218 口径一致
        switch SeasonOverride(rawValue: raw) ?? .auto {
        case .normal: return nil
        case .xmas:   return SeasonFx.xmasEnabled ? .christmas : nil
        case .spring: return SeasonFx.cnyEnabled ? .spring : nil
        case .auto:
            switch FestivalCalendar.theme()?.kind {
            case .xmas:   return SeasonFx.xmasEnabled ? .christmas : nil
            case .spring: return SeasonFx.cnyEnabled ? .spring : nil
            default:      return nil
            }
        }
    }

    /// 冷启动时先盖一层和系统启动屏同色的白纱，再 0.4s 淡出到内容。
    /// 系统启动屏（LaunchBG 浅色）→ App 深色启动页那一跳，靠这层淡出接住，变成一次柔和的明暗过渡。
    /// 只在本进程第一次出现启动页（冷启动那一刻）盖白纱；
    /// 登录成功后的二次 loading 不能再闪白
    private static var coldStartVeilDone = false
    @State private var veil = !SplashView.coldStartVeilDone

    var body: some View {
        content
            .overlay {
                if !compact {
                    Color(red: 0.973, green: 0.980, blue: 0.992)
                        .ignoresSafeArea()
                        .opacity(veil ? 1 : 0)
                        .allowsHitTesting(false)
                }
            }
            .onAppear {
                guard !compact else { return }
                SplashView.coldStartVeilDone = true
                withAnimation(.easeInOut(duration: 0.4)) { veil = false }
            }
    }

    @ViewBuilder
    private var content: some View {
        if let f = festival {
            festivalBody(f)
        } else {
            plainBody
        }
    }

    // MARK: 节日版

    private func festivalBody(_ f: FestivalTheme) -> some View {
        ZStack {
            // 底：和主界面同一套季节渐变。启动页与主界面同底，退出时只有 logo 淡出，
            // 不会整屏色阶平移（原来满幅照片的平均色比主界面亮一档，切换看着像闪一下）
            ACCBackground()
                .ignoresSafeArea()

            Image(f.background)
                .resizable()
                .scaledToFill()
                .ignoresSafeArea()
                .opacity(0.55)
                .overlay(
                    LinearGradient(stops: [
                        .init(color: SeasonTheme.palette.bgStops[0].opacity(0.55), location: 0),
                        .init(color: .clear, location: 0.34),
                        .init(color: .clear, location: 0.64),
                        .init(color: SeasonTheme.palette.bgStops[2].opacity(0.78), location: 1)
                    ], startPoint: .top, endPoint: .bottom)
                )

            VStack(spacing: compact ? 14 : 18) {
                Image(f.mark)
                    .resizable()
                    .scaledToFit()
                    .frame(width: compact ? 148 : 200)
                    .shadow(color: .black.opacity(f.shadowAlpha), radius: 18, y: 8)

                if !compact {
                    Text("爱查查")
                        .font(.system(size: 19, weight: .semibold))
                        .foregroundStyle(f.titleColor)
                    Text(f.tagline)
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(f.subColor)
                }

                if let caption = caption {
                    HStack(spacing: 9) {
                        ProgressView()
                            .tint(f.subColor)
                            .scaleEffect(0.85)
                        Text(caption)
                            .font(.system(size: 13, weight: .medium))
                            .foregroundStyle(f.titleColor)
                    }
                    .padding(.horizontal, 16)
                    .frame(height: 38)
                    .background(Color.black.opacity(0.22), in: Capsule())
                    .overlay(Capsule().strokeBorder(Color.white.opacity(0.18), lineWidth: 0.8))
                }
            }
            .padding(.horizontal, 24)
            .offset(y: compact ? 0 : -36)
        }
        .overlay(alignment: .bottom) {
            HStack(spacing: 6) {
                Image(systemName: "network")
                    .font(.system(size: 11, weight: .semibold))
                Text("IPv6")
                    .font(.system(size: 12, weight: .semibold, design: .monospaced))
            }
            .foregroundStyle(net.hasIPv6 ? f.subColor : Color.white.opacity(0.45))
            .padding(.horizontal, 12)
            .frame(height: 26)
            .background(Color.black.opacity(0.25), in: Capsule())
            .overlay(Capsule().strokeBorder(Color.white.opacity(0.16), lineWidth: 0.8))
            .padding(.bottom, 34)
        }
    }

    // MARK: 常规版

    private var plainBody: some View {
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

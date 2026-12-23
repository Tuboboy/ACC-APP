import SwiftUI
#if canImport(UIKit)
import UIKit
#endif
#if canImport(AppKit)
import AppKit
#endif

/// 底部 Tab 的第三个：原生「设置」
struct SettingsView: View {
    @EnvironmentObject private var app: AppModel
    @ObservedObject private var web = WebController.shared
    @ObservedObject private var updates = UpdateCenter.shared
    @State private var confirmLogout = false
    @State private var showContact = false
    @State private var showAbout = false
    /// 关于页内容的自然高度，用来把弹层收紧到内容那么高
    @State private var aboutHug: CGFloat = 0
    @AppStorage("acc.appIconChoice") private var appIconChoiceRaw = AppIconChoice.light.rawValue

    /// 只有管理员才看到全局设置与管理入口
    private var isAdmin: Bool { app.role == "admin" }

    var body: some View {
        AccNavStack {
            ScrollViewReader { proxy in
            ScrollView {
                VStack(spacing: 14) {
                    ACCHeader(title: "设置", subtitle: "账号、站点与本地数据") {
                        EmptyView()
                    }
                    .padding(.bottom, 2)

                    profileCard

                    settingsGroup("账号") {
                        settingsRow {
                            SheetLink(title: "修改密码", symbol: "key") {
                                AccountPasswordView()
                            }
                        }
                        if !isAdmin {
                            rowDivider
                            settingsRow {
                                SheetLink(title: "修改用户名", symbol: "person.text.rectangle") {
                                    AccountNameView()
                                }
                            }
                        }
                    }

                    settingsGroup("外观") {
                        settingsRow {
                            Button {
                                Haptics.light()
                                IconPickerHub.shared.show = true
                            } label: {
                                HStack(spacing: 12) {
                                    // 与其它行的 24pt 图标列对齐，避免这一行文字整体右移
                                    settingsIconArt(AppIconChoice(rawValue: appIconChoiceRaw) ?? .light, size: 24)
                                    Text("App 图标")
                                        .foregroundStyle(ACCTheme.ink)
                                    Spacer(minLength: 8)
                                    Text((AppIconChoice(rawValue: appIconChoiceRaw) ?? .light).title)
                                        .font(.system(size: 12))
                                        .foregroundStyle(ACCTheme.muted)
                                    Image(systemName: "chevron.right")
                                        .font(.system(size: 12, weight: .semibold))
                                        .foregroundStyle(ACCTheme.muted.opacity(0.5))
                                }
                                // Mac 上 List/ScrollView 的行没有默认点击区，补一层，整行都能点
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                        }
                    }

                    if isAdmin {
                        settingsGroup("站点管理") {
                            settingsRow {
                                SheetLink(title: "全局设置", symbol: "slider.horizontal.3") {
                                    GlobalSettingsView()
                                }
                            }
                            rowDivider
                            settingsRow {
                                row("全局设置（网页版）", "safari", "公告文本、账号增删、访问记录、图标上传") { app.openPanel("btnNotice") }
                            }
                            rowDivider
                            settingsRow {
                                row("网页版（完整功能）", "rectangle.on.rectangle", "整页网页版：顶栏、模块导航、所有管理浮层都在") {
                                    app.openFullSite()
                                }
                            }
                        }
                    }

                    settingsGroup("诊断与记录") {
                        settingsRow {
                            SheetLink(title: "连接诊断", symbol: "antenna.radiowaves.left.and.right") {
                                DiagnosticsView()
                            }
                        }
                        rowDivider
                        settingsRow {
                            SheetLink(title: "更新日志", symbol: "clock.arrow.circlepath") {
                                ChangelogView()
                            }
                        }
                        rowDivider
                        settingsRow {
                            SheetLink(title: "操作日志", symbol: "list.bullet.clipboard") {
                                OpLogView()
                            }
                        }
                        rowDivider
                        settingsRow {
                            SheetLink(title: "留言板", symbol: "text.bubble", tracking: 8.5) {
                                BoardView()
                            }
                        }
                    }

                    settingsGroup("关于与更新") {
                        settingsRow {
                            Button {
                                Haptics.light()
                                #if os(macOS)
                                // Mac 版按 dmg 发布，站点的 ipa 更新包不适用，直接去发布页
                                if let u = URL(string: "https://github.com/Tuboboy/ACC-APP/releases") {
                                    NSWorkspace.shared.open(u)
                                }
                                #else
                                Task { await updates.check() }
                                #endif
                            } label: {
                                HStack(spacing: 12) {
                                    Image(systemName: "arrow.triangle.2.circlepath")
                                        .font(.system(size: 17))
                                        .frame(width: 24, alignment: .center)
                                        .foregroundStyle(ACCTheme.accent)
                                    Text("检查更新").foregroundStyle(ACCTheme.ink)
                                    Spacer(minLength: 8)
                                    if updates.checking {
                                        ProgressView().scaleEffect(0.7)
                                    } else {
                                        Text(updateStateText)
                                            .font(.system(size: 12))
                                            .foregroundStyle(updates.hasUpdate ? ACCTheme.accent : ACCTheme.muted)
                                    }
                                }
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                        }
                        rowDivider
                        settingsRow {
                            Button {
                                Haptics.light()
                                showContact = true
                            } label: {
                                HStack(spacing: 12) {
                                    Image(systemName: "person.crop.circle.badge.questionmark")
                                        .font(.system(size: 17))
                                        .frame(width: 24, alignment: .center)
                                        .foregroundStyle(ACCTheme.accent)
                                    Text("联系作者").foregroundStyle(ACCTheme.ink)
                                    Spacer(minLength: 8)
                                    Image(systemName: "chevron.right")
                                        .font(.system(size: 12, weight: .semibold))
                                        .foregroundStyle(ACCTheme.muted.opacity(0.5))
                                }
                                // Mac 上 List/ScrollView 的行没有默认点击区，补一层，整行都能点
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                        }
                        rowDivider
                        settingsRow {
                            Button {
                                Haptics.light()
                                showAbout = true
                            } label: {
                                HStack(spacing: 12) {
                                    Image(systemName: "info.circle")
                                        .font(.system(size: 17))
                                        .frame(width: 24, alignment: .center)
                                        .foregroundStyle(ACCTheme.accent)
                                    // 按字位排：关在第 1 个字位，于在第 4 个字位（与上一行「联系作者」的「者」同列）
                                    (Text("关") + Text("\u{3000}\u{3000}") + Text("于"))
                                        .foregroundStyle(ACCTheme.ink)
                                    Spacer(minLength: 8)
                                    Image(systemName: "chevron.right")
                                        .font(.system(size: 12, weight: .semibold))
                                        .foregroundStyle(ACCTheme.muted.opacity(0.5))
                                }
                                // Mac 上 List/ScrollView 的行没有默认点击区，补一层，整行都能点
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                        }
                    }

                    Button(role: .destructive) {
                        Haptics.light()
                        confirmLogout = true
                    } label: {
                        Text("退出登录")
                            .font(.system(size: 16, weight: .medium))
                            .foregroundStyle(Color.red)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 14)
                            .accGlass(radius: 22)
                    }
                    .buttonStyle(.plain)
                    .padding(.top, 2)
                    .id("setEnd")
                }
                .padding(.horizontal, 16)
                .padding(.top, 10)
                .padding(.bottom, 104)
                #if os(macOS)
                .frame(maxWidth: 760)
                .frame(maxWidth: .infinity)
                #endif
            }
            .background(ACCBackground())
            .accHideNavigationBar()
            #if DEBUG
            .onAppear {
                guard ProcessInfo.processInfo.arguments.contains("-setBottom") else { return }
                DispatchQueue.main.asyncAfter(deadline: .now() + 2.5) {
                    proxy.scrollTo("setEnd", anchor: .bottom)
                }
            }
            #endif
            }
        }
        .navigationBarTitleDisplayMode(.inline)
            // 进出二级页时保持 Tab 栏常驻，避免它的高度变化把列表重新夹紧
            #if os(iOS)
        .accShowTabBar()
        #endif
            // 悬浮玻璃栏自身还有外边距，补一点尾部留白让最后一排完整露出来
            .safeAreaInset(edge: .bottom, spacing: 0) {
                Color.clear.frame(height: 78)
            }
            .sheet(isPresented: $showContact) {
                #if os(macOS)
                ContactAuthorSheet()
                    .accUnifiedSheet()
                    .frame(minWidth: 560, minHeight: 620)
                #else
                ContactAuthorSheet()
                    .accUnifiedSheet(pageOnPad: false)
                #endif
            }
            .sheet(isPresented: $showAbout) {
                #if os(macOS)
                AccNavStack { AboutView() }
                    .accUnifiedSheet()
                    .frame(minWidth: 720, minHeight: 680)
                #else
                AccNavStack { AboutView(hug: $aboutHug) }
                    .accUnifiedSheet(pageOnPad: false)
                    .accFixedDetent(min(max(aboutHug > 0 ? aboutHug + 24 : 572, 420), 820))
                    #if DEBUG
                    .overlay(alignment: .topLeading) {
                        if ProcessInfo.processInfo.arguments.contains("-sheetProbe") {
                            Text("hug \(Int(aboutHug))").font(.system(size: 11, weight: .bold, design: .monospaced))
                                .foregroundStyle(.red).padding(3).background(.white)
                        }
                    }
                    #endif
                #endif
            }
            // 用 alert 而不用 confirmationDialog：后者挂在整张列表容器上时没有真实锚点，
            // iOS 26 起系统会按容器上沿画成气泡，气泡会跑到屏幕上方的「修改密码」一带。
            .alert("退出登录", isPresented: $confirmLogout) {
                Button("取消", role: .cancel) {}
                Button("退出登录", role: .destructive) {
                    Haptics.medium()
                    app.logout()
                }
            } message: {
                Text("退出后需要重新登录，确定退出？")
            }
            #if DEBUG
            .onAppear {
                if ProcessInfo.processInfo.arguments.contains("-logoutConfirm") { confirmLogout = true }
                if ProcessInfo.processInfo.arguments.contains("-contact") { showContact = true }
                if ProcessInfo.processInfo.arguments.contains("-about") { showAbout = true }
                if ProcessInfo.processInfo.arguments.contains("-iconPicker"),
                   !AppIconPickerView.autoOpened {
                    AppIconPickerView.autoOpened = true
                    DispatchQueue.main.asyncAfter(deadline: .now() + 1) { IconPickerHub.shared.show = true }
                }
                let a = ProcessInfo.processInfo.arguments
                #if canImport(UIKit)
                // 截图核对设置页底部对齐：直接把列表拉到底
                if a.contains("-setBottom") {
                    DispatchQueue.main.asyncAfter(deadline: .now() + 2) {
                        for scene in UIApplication.shared.connectedScenes {
                            guard let ws = scene as? UIWindowScene else { continue }
                            for w in ws.windows {
                                if let sv = SettingsView.deepScroll(w) {
                                    sv.setContentOffset(CGPoint(x: 0, y: 99999), animated: false)
                                    return
                                }
                            }
                            print("SETBOTTOM no scroll in scene")
                        }
                    }
                }
                if let raw = a.first(where: { $0.hasPrefix("-iconAuto=") })?.split(separator: "=").last,
                   let c = AppIconChoice(rawValue: String(raw)) {
                    DispatchQueue.main.asyncAfter(deadline: .now() + 2) {
                        print("AUTOTRY \(c.alternateName ?? "nil") supports=\(UIApplication.shared.supportsAlternateIcons)")
                        UIApplication.shared.setAlternateIconName(c.alternateName) { e in
                            if let e = e as NSError? { print("AUTOFAIL \(e.domain) \(e.code) \(e.localizedDescription)") }
                            else { print("AUTOSUCCESS \(UIApplication.shared.alternateIconName ?? "nil")") }
                        }
                    }
                }
                #endif
            }
            #endif
        }
    #if DEBUG && canImport(UIKit)
    /// 调试用：在视图树里找可滚动的那层 ScrollView
    static func deepScroll(_ v: UIView) -> UIScrollView? {
        if let sv = v as? UIScrollView, sv.contentSize.height > sv.bounds.height + 1 { return sv }
        for sub in v.subviews { if let f = deepScroll(sub) { return f } }
        return nil
    }
    #endif

    // MARK: 页面组件

    private var profileCard: some View {
        HStack(spacing: 12) {
            ZStack {
                Circle()
                    .fill(ACCTheme.accent.opacity(0.16))
                    .frame(width: 46, height: 46)
                Text(String((app.sessionName.isEmpty ? "客" : app.sessionName).prefix(1)))
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(ACCTheme.accent)
            }
            VStack(alignment: .leading, spacing: 3) {
                Text(app.sessionName.isEmpty ? "已登录" : app.sessionName)
                    .font(.system(size: 16, weight: .medium))
                    .foregroundStyle(ACCTheme.ink)
                Text(app.role == "admin" ? "管理员" : "普通用户")
                    .font(.system(size: 11))
                    .foregroundStyle(ACCTheme.muted)
            }
            Spacer(minLength: 0)
        }
        .padding(16)
        .accGlass(radius: 22)
    }

    private var rowDivider: some View {
        Divider().opacity(0.5).padding(.leading, 52)
    }

    /// 「App 图标」那一行左边的小图：Mac 用当前真正会显示的那张（已按 macOS 图标网格重排）
    @ViewBuilder
    private func settingsIconArt(_ choice: AppIconChoice, size: CGFloat) -> some View {
        #if os(macOS)
        if let img = MacAppIcon.image(for: choice) {
            Image(nsImage: img)
                .resizable()
                .interpolation(.high)
                .frame(width: size, height: size)
        } else {
            fallbackIconArt(choice, size: size)
        }
        #else
        fallbackIconArt(choice, size: size)
        #endif
    }

    private func fallbackIconArt(_ choice: AppIconChoice, size: CGFloat) -> some View {
        Image(choice.preview)
            .resizable()
            .interpolation(.high)
            .frame(width: size, height: size)
            .clipShape(RoundedRectangle(cornerRadius: size * 0.27, style: .continuous))
    }

    private func settingsRow<C: View>(@ViewBuilder _ content: () -> C) -> some View {
        content()
            .padding(.horizontal, 16)
            .padding(.vertical, 13)
            .contentShape(Rectangle())
    }

    private func settingsGroup<C: View>(_ title: String, @ViewBuilder _ content: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(ACCTheme.ink)
                .padding(.leading, 4)
            VStack(spacing: 0) { content() }
                .accGlass(radius: 22)
        }
    }

    private var updateStateText: String {
        if updates.hasUpdate, let v = updates.release?.version { return "可更新 v\(v)" }
        // 版本号一律和包名 / 内部版本号同一个写法（25-3），不再露纯整数构建号
        return updates.message ?? "当前 v\(updates.currentVersion)（\(updates.currentBuildName)）"
    }

    private func row(_ title: String, _ symbol: String, _ subtitle: String?, action: @escaping () -> Void) -> some View {
        Button {
            Haptics.light()
            action()
        } label: {
            HStack(spacing: 12) {
                Image(systemName: symbol)
                    .font(.system(size: 16))
                    .frame(width: 24)
                    .foregroundStyle(Color.accentColor)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).foregroundStyle(.primary)
                    if let s = subtitle {
                        Text(s).font(.system(size: 11)).foregroundStyle(.secondary)
                    }
                }
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.tertiary)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

// MARK: - App 图标切换
/// 六套图标：四套常驻玻璃风 + 两套节日限定，其余走 iOS 原生 alternate icon
enum AppIconChoice: String, CaseIterable, Identifiable {
    case light, brand, soft, classic, xmas, spring

    var id: String { rawValue }

    var alternateName: String? {
        switch self {
        case .light:   return nil
        case .brand:   return "IconBrand"
        case .soft:    return "IconSoft"
        case .classic: return "IconClassic"
        case .xmas:    return "IconXmas"
        case .spring:  return "IconCny"
        }
    }

    var title: String {
        switch self {
        case .light:   return "液态玻璃"
        case .brand:   return "品牌蓝"
        case .soft:    return "深蓝·调浅"
        case .classic: return "原版深蓝"
        case .xmas:    return "圣诞"
        case .spring:  return "羊年春节"
        }
    }

    var subtitle: String {
        switch self {
        case .light:   return "iOS 26 玻璃质感"
        case .brand:   return "浅底 + 蓝色玻璃"
        case .soft:    return "蓝底 + 冰白玻璃"
        case .classic: return "深蓝底 + 白色玻璃"
        case .xmas:    return "松绿底 + 红柄"
        case .spring:  return "中国红 + 烫金"
        }
    }

    var preview: String {
        switch self {
        case .light:   return "IconPreviewLight"
        case .brand:   return "IconPreviewBrand"
        case .soft:    return "IconPreviewSoft"
        case .classic: return "IconPreviewClassic"
        case .xmas:    return "IconPreviewXmas"
        case .spring:  return "IconPreviewCny"
        }
    }

    #if os(macOS)
    /// Mac：换 Dock 里显示的图标（不改安装包，重启后按记录恢复）。
    /// iOS 那几套是整块方图，交给 MacAppIcon 按 macOS 图标网格重排后再用。
    static func applyOnMac(_ choice: AppIconChoice) {
        MacAppIcon.apply(choice)
    }
    #endif

    static var current: AppIconChoice {
        #if canImport(UIKit)
        guard let name = UIApplication.shared.alternateIconName else { return .light }
        return allCases.first(where: { $0.alternateName == name }) ?? .light
        #else
        return AppIconChoice(rawValue: UserDefaults.standard.string(forKey: "acc.appIconChoice") ?? "") ?? .light
        #endif
    }

    /// 皮肤切换时让图标跟着走：只在当前是「液态玻璃 / 节日图标」时自动跟随，
    /// 用户手动挑过品牌蓝、深蓝这几套就尊重选择，不去覆盖
    static func syncWithSeason() {
        let cur = current
        guard cur == .light || cur == .xmas || cur == .spring else { return }
        let want: AppIconChoice
        switch SeasonTheme.kind {
        case .xmas:   want = .xmas
        case .spring: want = .spring
        case .normal: want = .light
        }
        guard want != cur else { return }
        #if canImport(UIKit)
        guard UIApplication.shared.supportsAlternateIcons else { return }
        UIApplication.shared.setAlternateIconName(want.alternateName) { err in
            if err == nil {
                UserDefaults.standard.set(want.rawValue, forKey: "acc.appIconChoice")
                NotificationCenter.default.post(name: AppIconChoice.didChange, object: nil)
            }
        }
        #endif
    }

    /// 图标变更通知：设置页那行副标题跟着刷新
    static let didChange = Notification.Name("acc.appIconDidChange")
}

/// 图标弹层入口：弹层挂在根视图上，换皮肤重建界面时不会被一起顶掉
final class IconPickerHub: ObservableObject {
    static let shared = IconPickerHub()
    @Published var show = false
}

struct AppIconPickerView: View {
    static var autoOpened = false
    @Environment(\.dismiss) private var dismiss
    @State private var selected: AppIconChoice = .light
    @State private var busy = false
    @AppStorage("acc.appIconChoice") private var appIconChoiceRaw = AppIconChoice.light.rawValue
    @AppStorage(FestivalSplashSetting.key) private var festivalSplash = true
    @AppStorage(SeasonOverride.key) private var seasonOverrideRaw = SeasonOverride.auto.rawValue

    private let columns = [
        GridItem(.flexible(), spacing: 12),
        GridItem(.flexible(), spacing: 12)
    ]

    /// Mac 端只用 iOS 的默认皮肤，节日限定图标不上架
    private var pickableChoices: [AppIconChoice] {
        #if os(macOS)
        return AppIconChoice.allCases.filter { $0 != .xmas && $0 != .spring }
        #else
        return AppIconChoice.allCases
        #endif
    }

    var body: some View {
        ScrollViewReader { proxy in
        ScrollView {
            VStack(spacing: 16) {
                #if !os(macOS)
                festivalRow
                    .id("festivalRow")
                #endif

                Group {
                    #if os(macOS)
                    Text("点一下立即切换，回到桌面就能看到新图标。")
                    #else
                    Text("点一下立即切换，回到桌面就能看到新图标。后两套是节日限定，平时也能手动用。")
                    #endif
                }
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 2)

                LazyVGrid(columns: columns, spacing: 12) {
                    ForEach(pickableChoices) { choice in
                        Button {
                            apply(choice)
                        } label: {
                            card(choice)
                        }
                        .buttonStyle(.plain)
                        .disabled(busy)
                    }
                }
            }
            .padding(20)
        }
        .navigationTitle("App 图标")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            // 以系统真实生效的备用图标为准；系统读不到时用本地记录，避免重新打开又跳回默认
            #if canImport(UIKit)
            if let name = UIApplication.shared.alternateIconName,
               let actual = AppIconChoice.allCases.first(where: { $0.alternateName == name }) {
                selected = actual
                appIconChoiceRaw = actual.rawValue
            } else {
                selected = AppIconChoice(rawValue: appIconChoiceRaw) ?? .light
            }
            #else
            selected = AppIconChoice(rawValue: appIconChoiceRaw) ?? .light
            #endif
            #if DEBUG
            let args = ProcessInfo.processInfo.arguments
            if let raw = args.first(where: { $0.hasPrefix("-iconSet=") })?.split(separator: "=").last,
               let choice = AppIconChoice(rawValue: String(raw)) {
                DispatchQueue.main.asyncAfter(deadline: .now() + 2.5) {
                    apply(choice)
                }
            }
            #endif
            #if DEBUG
            // 模拟用户点分段：-seasonTap=spring（走真实的 onChange + 收起流程）
            if let raw = args.first(where: { $0.hasPrefix("-seasonTap=") })?.split(separator: "=").last {
                DispatchQueue.main.asyncAfter(deadline: .now() + 3) {
                    seasonOverrideRaw = String(raw)
                }
            }
            if ProcessInfo.processInfo.arguments.contains("-pickerBottom") {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) {
                    withAnimation { proxy.scrollTo("festivalRow", anchor: .bottom) }
                }
            }
            #endif
        }

        }
    }

    /// 节日皮肤：自动跟随日期，也可以手动锁定，改完立刻重绘
    private var festivalRow: some View {
        VStack(alignment: .leading, spacing: 12) {
            Toggle(isOn: $festivalSplash) {
                VStack(alignment: .leading, spacing: 3) {
                    Text("节日启动页")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(ACCTheme.ink)
                    Text("到日子自动换成节日启动页，平时用常规启动页")
                        .font(.system(size: 11))
                        .foregroundStyle(ACCTheme.muted)
                }
            }
            .tint(SeasonTheme.palette.accent)
            .onChange(of: festivalSplash) { _ in
                NotificationCenter.default.post(name: SeasonTheme.didChange, object: nil)
            }

            Divider().opacity(0.5)

            HStack(spacing: 8) {
                Text("节日皮肤")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(ACCTheme.ink)
                Spacer(minLength: 0)
                Text(seasonStatusText)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(SeasonTheme.palette.accent)
            }

            Picker("节日皮肤", selection: $seasonOverrideRaw) {
                ForEach(SeasonOverride.allCases) { opt in
                    Text(opt.title).tag(opt.rawValue)
                }
            }
            .pickerStyle(.segmented)
            .onChange(of: seasonOverrideRaw) { raw in
                if let v = SeasonOverride(rawValue: raw) {
                    SeasonOverride.set(v)
                }
                Haptics.select()
                // 先收起弹层，再切皮肤：整棵界面会重建，同时收起就不会和弹层关闭打架
                IconPickerHub.shared.show = false
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
                    NotificationCenter.default.post(name: SeasonTheme.didChange, object: nil)
                }
            }

            Text("自动：圣诞 12/20–26、春节除夕到元宵。启动页、界面底色、卡片、按钮配色一起换，图标仍在下面手动选。")
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            // 与网页 v1.9.218 一致：管理员关掉全站节日主题后，本机选节日皮肤也不生效
            if !SeasonFx.xmasEnabled || !SeasonFx.cnyEnabled {
                Text("管理员已在全站关闭" + (!SeasonFx.xmasEnabled ? "「圣诞」" : "")
                     + (!SeasonFx.cnyEnabled ? "「羊年春节」" : "") + "主题，选它也不会生效。")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .background {
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .fill(ACCTheme.card(0.52))
        }
        .overlay {
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .strokeBorder(ACCTheme.edge(0.9), lineWidth: 0.8)
        }
    }

    private var seasonStatusText: String {
        switch SeasonTheme.kind {
        case .normal: return "当前：常规"
        case .xmas:   return "当前：圣诞"
        case .spring: return "当前：羊年春节"
        }
    }

    /// 图标预览：Mac 上直接用「切过去之后 Dock 会长那样」的渲染图，所见即所得
    @ViewBuilder
    private func iconArt(_ choice: AppIconChoice) -> some View {
        #if os(macOS)
        if let img = MacAppIcon.image(for: choice) {
            Image(nsImage: img)
                .resizable()
                .interpolation(.high)
                .frame(width: 76, height: 76)
        } else {
            fallbackArt(choice)
        }
        #else
        fallbackArt(choice)
        #endif
    }

    private func fallbackArt(_ choice: AppIconChoice) -> some View {
        Image(choice.preview)
            .resizable()
            .interpolation(.high)
            .frame(width: 76, height: 76)
            .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .strokeBorder(Color.black.opacity(0.06), lineWidth: 0.8)
            }
    }

    private func card(_ choice: AppIconChoice) -> some View {
        let isSelected = selected == choice
        return VStack(spacing: 8) {
            ZStack(alignment: .topTrailing) {
                iconArt(choice)

                if isSelected {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 19, weight: .semibold))
                        .symbolRenderingMode(.palette)
                        .foregroundStyle(.white, Color.accentColor)
                        .offset(x: 7, y: -7)
                }
            }

            Text(choice.title)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(ACCTheme.ink)
            Text(choice.subtitle)
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .minimumScaleFactor(0.85)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 14)
        .background {
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .fill(ACCTheme.card(isSelected ? 0.78 : 0.52))
        }
        .overlay {
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .strokeBorder(isSelected ? Color.accentColor.opacity(0.55) : ACCTheme.edge(0.9),
                              lineWidth: isSelected ? 1.6 : 0.8)
        }
    }

    private func apply(_ choice: AppIconChoice) {
        guard !busy else { return }
        guard choice != selected else { return }
        #if canImport(UIKit)
        guard UIApplication.shared.supportsAlternateIcons else {
            ToastHub.shared.show("当前安装方式不支持切换图标")
            return
        }
        #else
        // Mac 上改运行时的 Dock 图标（安装包里的图标不变），下次启动自动恢复所选
        selected = choice
        appIconChoiceRaw = choice.rawValue
        AppIconChoice.applyOnMac(choice)
        Haptics.light()
        ToastHub.shared.show("已切换到「\(choice.title)」")
        return
        #endif

        // 先落选中态和本地记录：即使系统那层确认框被划掉，重新进来也不会回退成默认图标
        let previous = selected
        selected = choice
        appIconChoiceRaw = choice.rawValue
        busy = true

        #if canImport(UIKit)
        UIApplication.shared.setAlternateIconName(choice.alternateName) { error in
            DispatchQueue.main.async {
                busy = false
                if let error {
                    selected = previous
                    appIconChoiceRaw = previous.rawValue
                    #if targetEnvironment(simulator)
                    ToastHub.shared.show("模拟器不支持切换 App 图标")
                    #else
                    ToastHub.shared.show("切换失败：\(error.localizedDescription)")
                    #endif
                } else {
                    Haptics.light()
                    ToastHub.shared.show("已切换到「\(choice.title)」")
                }
            }
        }
        #endif
    }

}

import SwiftUI

// MARK: - 全局视觉：对齐网页版「液态玻璃」设计语言

enum ACCPerf {
    /// 只有 iOS 26 的原生 Liquid Glass 才用实时模糊材质；
    /// iOS 16–25 的 UIVisualEffectView 在滚动列表上逐帧重算背板，张卡片一多就掉帧
    static var richGlass: Bool {
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("-legacyui") { return false }
        #endif
        if #available(iOS 26.0, *) { return true }
        return false
    }
}

enum ACCTheme {
    static let brand = Color(red: 0.184, green: 0.435, blue: 0.929)      // #2F6FED
    static let brandDeep = Color(red: 0.102, green: 0.302, blue: 0.561)  // #1A4D8F
    static let brandLight = Color(red: 0.357, green: 0.573, blue: 0.902) // #5B93E6
    /// 文字色跟随节日皮肤：平时是深墨，节日皮肤换成浅色
    static var ink: Color { SeasonTheme.palette.ink }
    static var muted: Color { SeasonTheme.palette.muted }
    static var accent: Color { SeasonTheme.palette.accent }

    /// 卡片填充：浅色主题是白色玻璃，节日皮肤换成压暗的黑玻璃（比底色深一档才像卡片）
    static func card(_ alpha: Double) -> Color {
        SeasonTheme.palette.isDark ? Color.black.opacity(alpha * 0.30)
                                   : Color.white.opacity(alpha)
    }

    /// 描边/高光：浅色主题是白边，节日皮肤换成一点暖色亮边
    static func edge(_ alpha: Double) -> Color {
        SeasonTheme.palette.isDark ? SeasonTheme.palette.cardTint.opacity(alpha * 0.26)
                                   : Color.white.opacity(alpha)
    }
    /// 列表行底色：节日皮肤下换成主题深色卡，避免系统黑底压出一条条黑带
    static var rowSurface: Color { SeasonTheme.palette.rowSurface }

    /// 列表行默认底色是系统背景（深色模式下就是纯黑），节日皮肤里必须清掉，
    /// 否则每条列表都是压在红色渐变上的一条黑带
    static func applyListAppearance() {
        #if canImport(UIKit)
        let festival = SeasonTheme.isFestival
        UITableView.appearance().backgroundColor = .clear
        UITableViewCell.appearance().backgroundColor = festival ? .clear : nil
        UITableViewCell.appearance().backgroundConfiguration = festival ? .clear() : nil
        #endif
    }

    /// 卡片描边：Mac 上没有 iOS 26 的白色玻璃高光，改用系统分隔线保证卡片边界可见
    static var cardBorder: Color {
        #if os(macOS)
        return Color(nsColor: .separatorColor).opacity(0.85)
        #else
        return SeasonTheme.palette.border
        #endif
    }

    static let ok = Color(red: 0.059, green: 0.541, blue: 0.337)         // #0F8A56
    static let warn = Color(red: 0.604, green: 0.416, blue: 0.063)        // #9A6A10

    static var brandGradient: LinearGradient {
        LinearGradient(colors: [brandLight, brand, brandDeep],
                       startPoint: .topLeading, endPoint: .bottomTrailing)
    }

    static var buttonGradient: LinearGradient {
        LinearGradient(colors: [Color(red: 0.416, green: 0.635, blue: 0.941), brand, brandDeep],
                       startPoint: .topLeading, endPoint: .bottomTrailing)
    }
}

/// 页面底色：iOS 26 用多层光晕；旧系统用一张轻量渐变，避免滚动时反复合成多层径向渐变
struct ACCBackground: View {
    /// 存一份当前皮肤：值随皮肤变化，SwiftUI 才会重算这张背景
    /// （空视图结构相同，切皮肤时会被当成没变化而跳过重绘）
    var kind: SeasonKind = SeasonTheme.kind

    var body: some View {
        Group {
            if kind != .normal {
                let p = SeasonTheme.palette
                ZStack {
                    LinearGradient(colors: p.bgStops, startPoint: .top, endPoint: .bottom)
                    ForEach(Array(p.glows.enumerated()), id: \.offset) { _, g in
                        RadialGradient(colors: [g.0, .clear],
                                       center: .init(x: g.1.x, y: g.1.y),
                                       startRadius: 0, endRadius: g.2)
                    }
                }
            } else if ACCPerf.richGlass {
                ZStack {
                    LinearGradient(colors: [Color(red: 0.973, green: 0.980, blue: 0.992),
                                            Color(red: 0.929, green: 0.949, blue: 0.980)],
                                   startPoint: .top, endPoint: .bottom)

                    RadialGradient(colors: [Color(red: 0.859, green: 0.906, blue: 1.0).opacity(0.95), .clear],
                                   center: .init(x: 0.02, y: -0.02), startRadius: 0, endRadius: 420)
                    RadialGradient(colors: [Color(red: 1.0, green: 0.902, blue: 0.824).opacity(0.75), .clear],
                                   center: .init(x: 1.02, y: -0.03), startRadius: 0, endRadius: 380)
                    RadialGradient(colors: [Color(red: 0.851, green: 0.957, blue: 0.918).opacity(0.75), .clear],
                                   center: .init(x: 0.5, y: 1.06), startRadius: 0, endRadius: 400)
                    RadialGradient(colors: [Color(red: 0.706, green: 0.804, blue: 1.0).opacity(0.34), .clear],
                                   center: .init(x: 0.9, y: 0.48), startRadius: 0, endRadius: 320)
                }
            } else {
                ZStack {
                    LinearGradient(stops: [
                        .init(color: Color(red: 0.855, green: 0.906, blue: 1.0), location: 0.00),
                        .init(color: Color(red: 0.929, green: 0.906, blue: 0.984), location: 0.42),
                        .init(color: Color(red: 0.851, green: 0.918, blue: 0.996), location: 0.72),
                        .init(color: Color(red: 0.855, green: 0.953, blue: 0.898), location: 1.00)
                    ], startPoint: .topLeading, endPoint: .bottomTrailing)
                    // 顶右一小块暖色，保留网页版晨光感，仍是单层线性渐变
                    LinearGradient(colors: [Color(red: 1.0, green: 0.914, blue: 0.855).opacity(0.55), .clear],
                                   startPoint: .topTrailing, endPoint: .center)
                }
            }
        }
        .ignoresSafeArea()
    }
}

/// 弹窗专用底色：比首页更明显一点，保证卡片弹出后一眼能看出是同一套品牌背景
struct ACCModalBackground: View {
    var kind: SeasonKind = SeasonTheme.kind

    var body: some View {
        #if os(macOS)
        // Mac 端二级页按系统弹层的观感走：干净的窗口底色，不要 iOS 那层彩色渐变幕布
        Color(nsColor: .windowBackgroundColor)
        #else
        ZStack {
            if kind != .normal {
                let p = SeasonTheme.palette
                LinearGradient(colors: p.modalStops, startPoint: .top, endPoint: .bottom)
                RadialGradient(colors: [p.modalGlow, .clear],
                               center: .init(x: 1.0, y: 0.0), startRadius: 0, endRadius: 320)
            } else {
            LinearGradient(stops: [
                .init(color: Color(red: 0.894, green: 0.929, blue: 1.0), location: 0.00),
                .init(color: Color(red: 0.945, green: 0.925, blue: 0.992), location: 0.46),
                .init(color: Color(red: 0.902, green: 0.945, blue: 1.0), location: 0.74),
                .init(color: Color(red: 0.910, green: 0.973, blue: 0.937), location: 1.00)
            ], startPoint: .topLeading, endPoint: .bottomTrailing)

            RadialGradient(colors: [Color(red: 1.0, green: 0.925, blue: 0.855).opacity(0.55), .clear],
                           center: .init(x: 1.0, y: 0.0), startRadius: 0, endRadius: 300)
            }
        }
        .ignoresSafeArea()
        #endif
    }
}

/// 玻璃卡片：iOS 26 用材质 + 半透明白；旧系统用不透明白卡，彻底避开实时模糊
struct ACCGlass: ViewModifier {
    var radius: CGFloat = 24
    var padding: CGFloat? = nil

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        content
            .padding(padding ?? 0)
            .background {
                Group {
                    #if os(macOS)
                    // Mac 上没有 iOS 26 的材质，白卡叠在浅底上会糊成一片：
                    // 直接用系统卡片色（浅色=纯白、深色=深灰），节日皮肤仍走压暗玻璃
                    if SeasonTheme.isFestival {
                        let p = SeasonTheme.palette
                        ZStack {
                            shape.fill(Color.black.opacity(0.22))
                            shape.fill(LinearGradient(colors: [p.cardTint.opacity(0.07),
                                                               p.cardTint.opacity(0.03),
                                                               p.cardTint.opacity(0.05)],
                                                      startPoint: .topLeading, endPoint: .bottomTrailing))
                        }
                    } else {
                        shape.fill(Color(nsColor: .secondarySystemGroupedBackground))
                    }
                    #else
                    if SeasonTheme.isFestival {
                        // 节日皮肤：不用系统材质（深色材质会把红底洗成粉灰），改用压暗的玻璃
                        let p = SeasonTheme.palette
                        ZStack {
                            shape.fill(Color.black.opacity(0.22))
                            shape.fill(LinearGradient(colors: [p.cardTint.opacity(0.07),
                                                               p.cardTint.opacity(0.03),
                                                               p.cardTint.opacity(0.05)],
                                                      startPoint: .topLeading, endPoint: .bottomTrailing))
                        }
                    } else {
                        // 卡片不再叠 .ultraThinMaterial：材质下面还压着一层 0.72/0.40/0.56 的白，
                        // 实拍几乎看不出模糊，却让每张卡在滚动时逐帧重算背板（iOS 26 掉帧的主因）。
                        // 这里用合成后的等效白度，观感一致、成本降到一次静态填充。
                        shape.fill(LinearGradient(colors: [ACCTheme.card(0.86),
                                                          ACCTheme.card(0.70),
                                                          ACCTheme.card(0.78)],
                                                 startPoint: .topLeading, endPoint: .bottomTrailing))
                    }
                    #endif
                }
            }
            .overlay(shape.strokeBorder(ACCPerf.richGlass ? ACCTheme.edge(0.72)
                                                          : ACCTheme.cardBorder, lineWidth: 1))
            #if os(macOS)
            .shadow(color: Color.black.opacity(0.07), radius: 10, x: 0, y: 4)
            #else
            .accShadow(Color(red: 0.067, green: 0.149, blue: 0.290).opacity(0.10),
                       radius: 22, y: 14)
            #endif
    }
}

/// 轻量玻璃底：给卡内小按钮/输入区用，旧系统退化为不透明白
struct ACCSoftFill: View {
    var radius: CGFloat = 14

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        Group {
            #if os(macOS)
            shape.fill(Color(nsColor: .quaternaryLabelColor).opacity(0.16))
            #else
            if #available(iOS 26.0, *), !SeasonTheme.isFestival {
                shape.fill(.ultraThinMaterial)
            } else {
                shape.fill(SeasonTheme.palette.softFill)
            }
            #endif
        }
    }
}

extension View {
    func accSoftFill(radius: CGFloat = 14) -> some View {
        background(ACCSoftFill(radius: radius))
    }

    /// 弹窗/二级页统一底色：隐藏 List/Form 系统底，让渐变从导航栏一直铺到底部
    func accModalSurface() -> some View {
        self
            .scrollContentBackground(.hidden)
            // iPad 上把内容收在 730 内居中（背景仍铺满），iPhone 无变化
            .accPadContentWidth()
            .background(ACCModalBackground())
            .tint(SeasonTheme.palette.accent)
            .accHideNavBarGlass()
            .modifier(MacSheetCloseOverlay())
    }

    /// 全 App 弹窗统一底色 + 透明列表底 + 隐藏导航栏毛玻璃
    func accUnifiedSheet(pageOnPad: Bool = true) -> some View {
        self.accModalSurface()
            .accSheetBackground()
            // 卡片弹层统一支持下滑关闭，所以不再提供「关闭」按钮
            .presentationDragIndicator(.visible)
            // iPad 上默认按整页呈现；关于、联系作者这类短内容传 false，改成贴着内容高度的小卡片
            .modifier(ACCPadPageSheet(enabled: pageOnPad))
            #if os(macOS)
            // 弹窗会把导航标题写进主窗口标题，关掉后要还原
            .onDisappear { MacWindowTuner.restoreTitleSoon() }
            #endif
    }

    /// 卡片弹窗的窗口底色，先于内容出现，避免弹出瞬间闪白
    @ViewBuilder
    func accSheetBackground() -> some View {
        if #available(iOS 16.4, *) {
            self.presentationBackground { ACCModalBackground() }
        } else {
            self
        }
    }

    /// 旧系统直接不加阴影：卡片阴影会额外开离屏缓冲，滚动时和实时模糊叠加更伤帧率
    @ViewBuilder
    func accShadow(_ color: Color = .black.opacity(0.10), radius: CGFloat,
                   x: CGFloat = 0, y: CGFloat = 0) -> some View {
        if #available(iOS 26.0, *) {
            // iPad 上的卡片比 iPhone 宽一倍多，同样半径的高斯模糊要盖住两倍多的像素，
            // 滚动时每帧都在重算。半径按 0.6、位移按 0.75 折下来，肉眼几乎看不出差别，开销降一档。
            let pad = ACCDevice.isPad
            shadow(color: color,
                   radius: pad ? radius * 0.6 : radius,
                   x: x, y: pad ? y * 0.75 : y)
        } else {
            self
        }
    }
}

extension View {
    func accGlass(radius: CGFloat = 24, padding: CGFloat? = nil) -> some View {
        modifier(ACCGlass(radius: radius, padding: padding))
    }

    /// iOS 26 起，列表滑到中间时系统会在顶部压一条「滚动边缘」玻璃（浅色下就是一条白带，
    /// 把内容盖成白块）。生成页这类自带大留白的表单不需要它，关掉后观感与静止时一致。
    func accNoTopScrollEdge() -> some View {
        modifier(ACCNoTopScrollEdge())
    }
}

// MARK: - Mac 二级页右上角关闭按钮
//
// iOS 是下滑关闭，Mac 的 sheet 没有手势，之前只能按 ESC 才退得掉。
// 这里用 SwiftUI 画一颗右上角「×」，点它走 dismiss，等价 ESC，所有走 accModalSurface 的弹层自动带上。

struct MacSheetCloseChip: View {
    @Environment(\.dismiss) private var dismiss
    @State private var hover = false

    var body: some View {
        Button {
            dismiss()
        } label: {
            Image(systemName: "xmark")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(hover ? Color.primary : Color.secondary)
                .frame(width: 26, height: 26)
                .background(Circle().fill(Color.primary.opacity(hover ? 0.15 : 0.08)))
                .overlay(Circle().strokeBorder(Color.primary.opacity(hover ? 0.10 : 0.05), lineWidth: 0.8))
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .help("关闭（Esc）")
        .onHover { hover = $0 }
        .padding(.trailing, 14)
    }
}

/// macOS 才真正挂关闭按钮；iOS 保持下滑关闭的既有观感。
/// 用 safeAreaInset 在内容上方留出一条空白title带，按钮不会压到任何内容。
struct MacSheetCloseOverlay: ViewModifier {
    func body(content: Content) -> some View {
        #if os(macOS)
        content.safeAreaInset(edge: .top, spacing: 0) {
            HStack(spacing: 0) {
                Spacer(minLength: 0)
                MacSheetCloseChip()
            }
            .padding(.top, 10)
            .padding(.bottom, 4)
        }
        #else
        content
        #endif
    }
}

/// 顶部品牌栏：渐变方块 LOGO + 标题 + 副标题 + 右侧操作
struct ACCHeader<Trailing: View>: View {
    let title: String
    var subtitle: String = ""
    @ViewBuilder var trailing: () -> Trailing

    var body: some View {
        HStack(spacing: 12) {
            Text("ACC")
                .font(.system(size: 14, weight: .heavy, design: .rounded))
                .foregroundStyle(.white)
                .frame(width: 38, height: 38)
                .background(LinearGradient(colors: SeasonTheme.palette.logoStops,
                                           startPoint: .topLeading, endPoint: .bottomTrailing),
                            in: RoundedRectangle(cornerRadius: 13, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 13, style: .continuous)
                    .strokeBorder(Color.white.opacity(0.45), lineWidth: 0.8))
                .accShadow(ACCTheme.brandDeep.opacity(0.35), radius: 10, y: 6)

            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.system(size: 24, weight: .bold))
                    .foregroundStyle(ACCTheme.ink)
                    .lineLimit(1)
                if !subtitle.isEmpty {
                    Text(subtitle)
                        .font(.system(size: 12))
                        .foregroundStyle(ACCTheme.muted)
                        .lineLimit(1)
                }
            }
            Spacer(minLength: 8)
            trailing()
        }
        .padding(.horizontal, 4)
    }
}




/// 只在 iOS 26 及以上关掉顶部滚动边缘效果（旧系统没有这个 API，也没有这条白带）
struct ACCNoTopScrollEdge: ViewModifier {
    @ViewBuilder func body(content: Content) -> some View {
        #if os(iOS)
        if #available(iOS 26.0, *) {
            content.scrollEdgeEffectStyle(.soft, for: .top)
        } else {
            content
        }
        #else
        content
        #endif
    }
}

extension View {
    /// iOS 上隐藏导航栏；Mac 没有导航栏，直接忽略
    @ViewBuilder func accHideNavigationBar() -> some View {
        #if os(iOS)
        self.toolbar(.hidden, for: .navigationBar)
        #else
        self
        #endif
    }

    /// iOS 上清掉导航栏毛玻璃底；Mac 没有这层，忽略
    @ViewBuilder func accHideNavBarGlass() -> some View {
        #if os(iOS)
        self.toolbarBackground(.hidden, for: .navigationBar)
        #else
        self
        #endif
    }
}



// MARK: - 卡片弹层：高度跟着内容走
//
// iOS 的 sheet 只有固定的几档 detent，内容短的卡片用 .large 会在下面留一大片空白。
// 这里用一份隐藏的探针把内容的自然高度量出来，再据此给一个 .height(h)：
//  · 内容矮 → 卡片就矮，底下不留空
//  · 内容高 → 顶到上限后额外提供 .large，继续上拖能放到全屏

struct ACSheetFitKey: PreferenceKey {
    static var defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
        value = max(value, nextValue())
    }
}

struct ACCAutoSheetMod: ViewModifier {
    /// 最小高度：内容再少也不压成一条
    var minHeight: CGFloat = 300
    /// 距屏幕顶部至少留出的空间，露出后面的页面
    var topGap: CGFloat = 72

    @State private var natural: CGFloat = 0

    @ViewBuilder
    func body(content: Content) -> some View {
        // iPad 上一律整页呈现，量出来的高度根本用不上；
        // 原来那份隐藏探针会把整个弹层的内容再渲染一遍（用户管理、记录列表这种大弹层等于白跑一次 body + 布局）
        if ACCDevice.isPad {
            content
                .accPadPageSheet()
                .presentationDetents([.large])
        } else {
            phoneBody(content)
        }
    }

    @ViewBuilder
    private func phoneBody(_ content: Content) -> some View {
        #if os(iOS)
        let screenH = UIScreen.main.bounds.height
        #else
        let screenH: CGFloat = 760
        #endif
        let cap = max(minHeight, screenH - topGap)
        let want = min(max(natural > 0 ? natural + 12 : minHeight, minHeight), cap)
        let tall = natural >= cap - 40

        content
            .background {
                content
                    .fixedSize(horizontal: false, vertical: true)
                    .background(GeometryReader { g in
                        Color.clear.preference(key: ACSheetFitKey.self, value: g.size.height)
                    })
                    .hidden()
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
            .onPreferenceChange(ACSheetFitKey.self) { v in
                guard v > 1 else { return }
                if abs(v - natural) > 0.5 { natural = v }
            }
            #if DEBUG
            .overlay(alignment: .topLeading) {
                if ProcessInfo.processInfo.arguments.contains("-sheetProbe") {
                    Text("probe \(Int(natural)) want \(Int(want)) cap \(Int(cap))")
                        .font(.system(size: 11, weight: .bold, design: .monospaced))
                        .foregroundStyle(.red)
                        .padding(4)
                        .background(.white)
                }
            }
            #endif
            // 量不到（内容里有 NavigationStack/List 时钟探针拿不到值时）退回全屏，宁可铺满也不压成一条
            .accPadPageSheet()
            .presentationDetents(natural <= 0 ? [.large]
                                : (tall ? [.height(cap), .large] : [.height(want)]))
    }
}

extension View {
    /// 卡片弹层高度按内容自适应（替代 .presentationDetents([.large]) 的死全屏）
    func accAutoSheet(minHeight: CGFloat = 300, topGap: CGFloat = 72) -> some View {
        modifier(ACCAutoSheetMod(minHeight: minHeight, topGap: topGap))
    }
}

// MARK: - iPad 适配（只对 iPad 生效，iPhone 尺寸/层级一行不动）

enum ACCDevice {
    /// 只有 iPad 返回 true；iPhone 与 Mac 都是 false
    static var isPad: Bool {
        #if os(iOS)
        return UIDevice.current.userInterfaceIdiom == .pad
        #else
        return false
        #endif
    }
}

extension View {
    /// iPad 上让卡片弹层按「整页」呈现，一次能显示更多内容；iPhone 保持原样
    @ViewBuilder
    func accPadPageSheet() -> some View {
        #if os(iOS)
        if #available(iOS 18.0, *), ACCDevice.isPad {
            self.presentationSizing(.page)
        } else {
            self
        }
        #else
        self
        #endif
    }

    /// 同 accPadPageSheet，但可关掉（短内容弹窗改用内容高度的小卡片）
    func accPadPageSheet(_ enabled: Bool) -> some View {
        modifier(ACCPadPageSheet(enabled: enabled))
    }

    /// iPad 上内容宽度收到 730 居中，避免 13 寸被拉成超宽一行；iPhone 不动
    @ViewBuilder
    func accPadContentWidth(_ maxWidth: CGFloat = 730) -> some View {
        if ACCDevice.isPad {
            self.frame(maxWidth: maxWidth).frame(maxWidth: .infinity)
        } else {
            self
        }
    }

    /// 原来写死的 `.presentationDetents([.height(h)])`：iPad 换成整页，手机端保持原高
    func accFixedDetent(_ phoneHeight: CGFloat) -> some View {
        modifier(ACCFixedSheetDetent(phoneHeight: phoneHeight))
    }
}

struct ACCPadPageSheet: ViewModifier {
    var enabled: Bool = true

    @ViewBuilder
    func body(content: Content) -> some View {
        #if os(iOS)
        if #available(iOS 18.0, *), ACCDevice.isPad {
            // enabled：整页（内容多的弹窗）；否则按内容自适应（关于、联系作者这类短卡片）
            if enabled {
                content.presentationSizing(.page)
            } else {
                // 短内容弹窗（关于/联系作者）：高度由 accFixedDetent 按内容算，这里不参与尺寸决策
                content
            }
        } else {
            content
        }
        #else
        content
        #endif
    }
}

struct ACCFixedSheetDetent: ViewModifier {
    var phoneHeight: CGFloat

    @ViewBuilder
    func body(content: Content) -> some View {
        if ACCDevice.isPad {
            // 关于、联系作者这类短弹窗：按内容高度给一张卡片，不再整页铺满。
            // +42 是 iPad 上导航标题条与上下留白的余量（不留会裁掉最后一行脚注）
            content.presentationDetents([.height(min(max(phoneHeight + 42, 500), 1040))])
        } else {
            content.presentationDetents([.height(phoneHeight)])
        }
    }
}

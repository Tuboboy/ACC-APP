import SwiftUI

/// 节日皮肤：圣诞 / 春节。与启动页共用同一套开关与日期窗口，
/// 打开后启动页、界面底色、卡片、文字、强调色一起变。
enum SeasonKind: String {
    case normal, xmas, spring
}

struct SeasonPalette {
    let kind: SeasonKind
    let isDark: Bool
    /// 页面底色渐变
    let bgStops: [Color]
    /// 页面上的柔光（颜色、位置、半径）
    let glows: [(Color, CGPoint, CGFloat)]
    /// 弹窗/二级页底色渐变
    let modalStops: [Color]
    let modalGlow: Color
    let ink: Color
    let muted: Color
    let accent: Color
    /// 卡片叠层的透明度系数（浅色主题 1.0，深色节日主题显著降低）
    let cardAlpha: Double
    /// 卡片叠层的颜色：平时纯白，节日皮肤带一点主题色，卡片才不显脏黑
    let cardTint: Color
    /// 卡内小按钮/输入区的底色
    let softFill: Color
    /// 卡片描边
    let border: Color
    /// 列表行底色（系统列表行自带黑底，节日皮肤下要显式换成主题深色卡）
    let rowSurface: Color
    /// 顶部 ACC 方块 LOGO 的渐变
    let logoStops: [Color]
    /// 状态栏与系统控件按深色渲染
    var colorScheme: ColorScheme? { isDark ? .dark : nil }
}

enum SeasonTheme {
    /// 当前生效的皮肤：调试参数优先，其次看开关与日期
    // MARK: 取色缓存
    // 皮肤跟随日期，原来每次读 ink/card/palette 都要读 UserDefaults、建 Calendar、比较日期，
    // 再拼二十来个 Color。卡片一多，滚动时每个 body 取一次色就是一笔实打实的开销（iPad 上更明显）。
    // 这里把「当前皮肤 + 调色板」缓存一天内有效的十分钟，切皮肤时手动清。
    private static var cachedKind: SeasonKind?
    private static var cachedPalette: SeasonPalette?
    private static var cacheStamp = Date.distantPast

    static func invalidateCache() {
        cachedKind = nil
        cachedPalette = nil
        cacheStamp = .distantPast
    }

    private static func ensureFresh() {
        let now = Date()
        if now.timeIntervalSince(cacheStamp) < 600 { return }
        cachedKind = nil
        cachedPalette = nil
        cacheStamp = now
    }

    static var kind: SeasonKind {
        ensureFresh()
        if let k = cachedKind { return k }
        let k = resolveKind()
        cachedKind = k
        return k
    }

    /// 当前生效的皮肤：调试参数优先，其次看开关与日期
    private static func resolveKind() -> SeasonKind {
        #if os(macOS)
        // Mac 版只用 iOS 的默认主题：不跟随节日（圣诞/春节）换肤，避免深底深字与配色割裂
        return .normal
        #endif
        #if DEBUG
        if let raw = ProcessInfo.processInfo.arguments.first(where: { $0.hasPrefix("-festival=") })?
            .split(separator: "=").last {
            switch raw {
            case "xmas":   return .xmas
            case "spring": return .spring
            case "normal": return .normal
            default:       break
            }
        }
        #endif
        // 先看用户是否手动锁定了一套皮肤（节日主题同样受全站开关约束，与网页 v1.9.218 一致）
        switch SeasonOverride.current {
        case .normal: return .normal
        case .xmas:   return SeasonFx.gate(.xmas)
        case .spring: return SeasonFx.gate(.spring)
        case .auto:   break
        }
        let on = UserDefaults.standard.object(forKey: FestivalSplashSetting.key) as? Bool ?? true
        guard on else { return .normal }
        switch FestivalCalendar.theme()?.kind {
        case .xmas:   return SeasonFx.gate(.xmas)
        case .spring: return SeasonFx.gate(.spring)
        default:      return .normal
        }
    }

    static var isFestival: Bool { kind != .normal }

    static var palette: SeasonPalette {
        let k = kind
        if let p = cachedPalette, p.kind == k { return p }
        let p = makePalette(k)
        cachedPalette = p
        return p
    }

    private static func makePalette(_ k: SeasonKind) -> SeasonPalette {
        switch k {
        case .normal:
            return SeasonPalette(
                kind: .normal,
                isDark: false,
                bgStops: [Color(red: 0.973, green: 0.980, blue: 0.992),
                          Color(red: 0.929, green: 0.949, blue: 0.980)],
                glows: [
                    (Color(red: 0.859, green: 0.906, blue: 1.0).opacity(0.95), CGPoint(x: 0.02, y: -0.02), 420),
                    (Color(red: 1.0, green: 0.902, blue: 0.824).opacity(0.75), CGPoint(x: 1.02, y: -0.03), 380),
                    (Color(red: 0.851, green: 0.957, blue: 0.918).opacity(0.75), CGPoint(x: 0.5, y: 1.06), 400),
                    (Color(red: 0.706, green: 0.804, blue: 1.0).opacity(0.34), CGPoint(x: 0.9, y: 0.48), 320)
                ],
                modalStops: [Color(red: 0.894, green: 0.929, blue: 1.0),
                             Color(red: 0.945, green: 0.925, blue: 0.992),
                             Color(red: 0.902, green: 0.945, blue: 1.0),
                             Color(red: 0.910, green: 0.973, blue: 0.937)],
                modalGlow: Color(red: 1.0, green: 0.925, blue: 0.855).opacity(0.55),
                ink: Color(red: 0.086, green: 0.125, blue: 0.173),
                muted: Color(red: 0.420, green: 0.467, blue: 0.529),
                accent: Color(red: 0.184, green: 0.435, blue: 0.929),
                cardAlpha: 1.0,
                cardTint: .white,
                softFill: Color.white.opacity(0.86),
                border: Color.black.opacity(0.05),
                rowSurface: Color.white,
                logoStops: [Color(red: 0.357, green: 0.573, blue: 0.902),
                            Color(red: 0.184, green: 0.435, blue: 0.929),
                            Color(red: 0.102, green: 0.302, blue: 0.561)])

        case .xmas:
            return SeasonPalette(
                kind: .xmas,
                isDark: true,
                bgStops: [Color(red: 0.051, green: 0.145, blue: 0.180),
                          Color(red: 0.055, green: 0.220, blue: 0.208),
                          Color(red: 0.027, green: 0.110, blue: 0.110)],
                glows: [
                    (Color(red: 0.310, green: 0.820, blue: 0.773).opacity(0.20), CGPoint(x: 0.86, y: -0.02), 460),
                    (Color(red: 0.894, green: 0.341, blue: 0.298).opacity(0.10), CGPoint(x: 0.05, y: 0.02), 360),
                    (Color(red: 0.541, green: 0.780, blue: 0.878).opacity(0.12), CGPoint(x: 0.5, y: 1.05), 460)
                ],
                modalStops: [Color(red: 0.055, green: 0.145, blue: 0.176),
                             Color(red: 0.047, green: 0.180, blue: 0.165),
                             Color(red: 0.031, green: 0.110, blue: 0.098)],
                modalGlow: Color(red: 0.392, green: 0.784, blue: 0.729).opacity(0.16),
                ink: Color(red: 0.914, green: 0.957, blue: 0.949),
                muted: Color(red: 0.635, green: 0.729, blue: 0.706),
                accent: Color(red: 0.914, green: 0.412, blue: 0.361),
                cardAlpha: 0.24,
                cardTint: Color(red: 0.882, green: 0.996, blue: 0.976),
                softFill: Color.white.opacity(0.09),
                border: Color.white.opacity(0.16),
                rowSurface: Color(red: 0.078, green: 0.169, blue: 0.169),
                logoStops: [Color(red: 0.243, green: 0.545, blue: 0.494),
                            Color(red: 0.125, green: 0.353, blue: 0.318),
                            Color(red: 0.071, green: 0.243, blue: 0.216)])

        case .spring:
            return SeasonPalette(
                kind: .spring,
                isDark: true,
                bgStops: [Color(red: 0.290, green: 0.043, blue: 0.063),
                          Color(red: 0.478, green: 0.078, blue: 0.098),
                          Color(red: 0.165, green: 0.024, blue: 0.035)],
                glows: [
                    (Color(red: 1.0, green: 0.796, blue: 0.478).opacity(0.16), CGPoint(x: 0.5, y: 1.02), 480),
                    (Color(red: 1.0, green: 0.855, blue: 0.612).opacity(0.10), CGPoint(x: 0.03, y: 0.0), 360),
                    (Color(red: 0.353, green: 0.0, blue: 0.024).opacity(0.30), CGPoint(x: 0.95, y: 0.42), 380)
                ],
                modalStops: [Color(red: 0.310, green: 0.047, blue: 0.067),
                             Color(red: 0.510, green: 0.082, blue: 0.102),
                             Color(red: 0.180, green: 0.027, blue: 0.039)],
                modalGlow: Color(red: 1.0, green: 0.812, blue: 0.510).opacity(0.20),
                ink: Color(red: 1.0, green: 0.949, blue: 0.878),
                muted: Color(red: 0.949, green: 0.788, blue: 0.647),
                accent: Color(red: 0.945, green: 0.760, blue: 0.435),
                cardAlpha: 0.20,
                cardTint: Color(red: 1.0, green: 0.937, blue: 0.851),
                softFill: Color.white.opacity(0.10),
                border: Color.white.opacity(0.22),
                rowSurface: Color(red: 0.251, green: 0.082, blue: 0.098),
                logoStops: [Color(red: 0.969, green: 0.827, blue: 0.561),
                            Color(red: 0.851, green: 0.639, blue: 0.286),
                            Color(red: 0.643, green: 0.435, blue: 0.153)])
        }
    }

    /// 切换节日皮肤时让界面立即重绘
    static let didChange = Notification.Name("acc.seasonThemeDidChange")
}

/// 让根视图在节日皮肤切换时重建界面（颜色都是静态计算的，需要一个触发器）
final class SeasonStore: ObservableObject {
    static let shared = SeasonStore()
    @Published private(set) var tick = 0

    func refresh() {
        SeasonTheme.invalidateCache()
        ACCTheme.applyListAppearance()
        tick &+= 1
    }
}

/// 节日主题的全站开关：管理员在后台「设置 · 主题」里关掉圣诞 / 春节后，
/// 所有人（含手动锁定节日皮肤的人）都回落到常规皮肤。
/// 值来自 /api/site 的 site.fx（网页端缓存在 localStorage 的 ai_site_v1.fx）。
enum SeasonFx {
    private static let xmasKey = "acc.siteFx.xmas"
    private static let cnyKey = "acc.siteFx.cny"

    /// 默认开启，与网页端 cfg = { xmas: 1, cny: 1 } 一致；拿到站点设置后覆盖
    static var xmasEnabled: Bool {
        UserDefaults.standard.object(forKey: xmasKey) as? Bool ?? true
    }

    static var cnyEnabled: Bool {
        UserDefaults.standard.object(forKey: cnyKey) as? Bool ?? true
    }

    /// 按站点开关收口皮肤
    static func gate(_ k: SeasonKind) -> SeasonKind {
        switch k {
        case .xmas:   return xmasEnabled ? .xmas : .normal
        case .spring: return cnyEnabled ? .spring : .normal
        case .normal: return .normal
        }
    }

    /// 写入站点开关；有变化时立刻重算皮肤（启动页与界面一起切）
    static func apply(xmas: Bool?, cny: Bool?) {
        let ud = UserDefaults.standard
        var changed = false
        if let x = xmas, (ud.object(forKey: xmasKey) as? Bool) != x {
            ud.set(x, forKey: xmasKey)
            changed = true
        }
        if let c = cny, (ud.object(forKey: cnyKey) as? Bool) != c {
            ud.set(c, forKey: cnyKey)
            changed = true
        }
        if changed {
            SeasonTheme.invalidateCache()
            SeasonStore.shared.refresh()
        }
    }
}

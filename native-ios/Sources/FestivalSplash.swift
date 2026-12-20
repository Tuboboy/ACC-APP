import SwiftUI

/// 节日启动页主题：圣诞 / 春节（丁未羊年）
struct FestivalTheme: Identifiable {
    enum Kind: String { case xmas, spring }

    let kind: Kind
    let background: String
    let mark: String
    let titleColor: Color
    let subColor: Color
    let tagline: String
    let shadowAlpha: Double

    var id: String { kind.rawValue }

    static let christmas = FestivalTheme(
        kind: .xmas,
        background: "SplashXmas",
        mark: "LaunchMarkWhite",
        titleColor: Color(red: 0.97, green: 0.99, blue: 1.0),
        subColor: Color(red: 0.84, green: 0.92, blue: 0.89),
        tagline: "Merry Christmas",
        shadowAlpha: 0.45)

    static let spring = FestivalTheme(
        kind: .spring,
        background: "SplashSpring",
        mark: "LaunchMarkGold",
        titleColor: Color(red: 1.0, green: 0.94, blue: 0.84),
        subColor: Color(red: 1.0, green: 0.87, blue: 0.66),
        tagline: "丁未羊年 · 新春快乐",
        shadowAlpha: 0.38)
}

enum FestivalCalendar {
    /// 春节（正月初一）日期表；元宵 = 初一 + 14 天，窗口从除夕前七天开始
    private static let springFestivals: [Int: (Int, Int)] = [
        2026: (2, 17), 2027: (2, 6), 2028: (1, 26), 2029: (2, 13), 2030: (2, 3)
    ]

    static func theme(for date: Date = Date()) -> FestivalTheme? {
        let cal = Calendar(identifier: .gregorian)
        let c = cal.dateComponents([.year, .month, .day], from: date)
        guard let y = c.year, let m = c.month, let d = c.day else { return nil }

        // 圣诞：12 月 20 日至 26 日
        if m == 12 && d >= 20 && d <= 26 { return .christmas }

        // 春节：除夕前七天 至 元宵节
        if let (fm, fd) = springFestivals[y],
           let cny = cal.date(from: DateComponents(year: y, month: fm, day: fd)),
           let start = cal.date(byAdding: .day, value: -8, to: cny),
           let end = cal.date(byAdding: .day, value: 14, to: cny) {
            let day = cal.startOfDay(for: date)
            if day >= cal.startOfDay(for: start) && day <= cal.startOfDay(for: end) {
                return .spring
            }
        }
        return nil
    }
}

enum FestivalSplashSetting {
    /// 设置里「节日启动页」开关，默认开
    static let key = "acc.festivalSplash"
}

/// 节日皮肤的取值方式：跟随日期自动，或手动锁定某一套
enum SeasonOverride: String, CaseIterable, Identifiable {
    case auto, normal, xmas, spring
    static let key = "acc.seasonOverride"

    var id: String { rawValue }

    var title: String {
        switch self {
        case .auto:   return "自动"
        case .normal: return "常规"
        case .xmas:   return "圣诞"
        case .spring: return "春节"
        }
    }

    static var current: SeasonOverride {
        SeasonOverride(rawValue: UserDefaults.standard.string(forKey: key) ?? "") ?? .auto
    }

    static func set(_ v: SeasonOverride) {
        UserDefaults.standard.set(v.rawValue, forKey: key)
    }
}

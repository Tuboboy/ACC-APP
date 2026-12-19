import SwiftUI
import AppKit
import UniformTypeIdentifiers

// MARK: - macOS 兼容层：把 iOS 源码里用到的 UIKit 语义在 Mac 上补齐
// 目标：native-ios 的业务视图与模型源码不改写法，直接在 Mac 上编译运行。

typealias UIImage = NSImage

extension Image {
    init(uiImage: NSImage) { self.init(nsImage: uiImage) }
}

extension Color {
    init(uiColor c: NSColor) { self.init(nsColor: c) }
    init(_ c: NSColor) { self.init(nsColor: c) }
}

extension NSImage {
    /// iOS 源码里用到 image.pngData()
    func pngData() -> Data? {
        guard let tiff = tiffRepresentation, let rep = NSBitmapImageRep(data: tiff) else { return nil }
        return rep.representation(using: .png, properties: [:])
    }
}

// MARK: 输入框的 iOS 键盘属性（Mac 上无意义，吞掉即可）

enum UIKeyboardType {
    case `default`, asciiCapable, numbersAndPunctuation, URL, numberPad, phonePad
    case namePhonePad, emailAddress, decimalPad, twitter, webSearch
}

enum MacAutocap { case never, words, sentences, characters }

extension View {
    func keyboardType(_ t: UIKeyboardType) -> some View { self }
    func textInputAutocapitalization(_ t: MacAutocap) -> some View { self }
    func autocorrectionDisabled(_ disabled: Bool) -> some View { self }
}

extension NSColor {
    /// 自适应明暗的动态色
    static func adaptive(light: NSColor, dark: NSColor) -> NSColor {
        NSColor(name: nil) { app in
            app.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? dark : light
        }
    }

    /// 页面底色（浅灰）
    static var systemGroupedBackground: NSColor {
        adaptive(light: NSColor(calibratedWhite: 0.955, alpha: 1),
                 dark: NSColor(calibratedWhite: 0.115, alpha: 1))
    }
    /// 卡片底色（白）
    static var secondarySystemGroupedBackground: NSColor {
        adaptive(light: .white, dark: NSColor(calibratedWhite: 0.165, alpha: 1))
    }
    static var tertiarySystemGroupedBackground: NSColor {
        adaptive(light: NSColor(calibratedWhite: 0.975, alpha: 1),
                 dark: NSColor(calibratedWhite: 0.135, alpha: 1))
    }
    static var systemBackground: NSColor {
        adaptive(light: .white, dark: NSColor(calibratedWhite: 0.115, alpha: 1))
    }
    static var secondarySystemBackground: NSColor {
        adaptive(light: NSColor(calibratedWhite: 0.955, alpha: 1),
                 dark: NSColor(calibratedWhite: 0.165, alpha: 1))
    }
    /// iOS 的浅灰填充：Mac 上改为柔和的中性浅灰，不再是深灰块
    static var tertiarySystemFill: NSColor {
        adaptive(light: NSColor(calibratedWhite: 0.945, alpha: 1),
                 dark: NSColor(calibratedWhite: 0.235, alpha: 1))
    }
    static var tertiaryLabel: NSColor { .tertiaryLabelColor }
    static var separator: NSColor {
        adaptive(light: NSColor(calibratedWhite: 0.90, alpha: 1),
                 dark: NSColor(calibratedWhite: 0.26, alpha: 1))
    }
}

// MARK: iOS 专有的导航栏标题模式

enum NavigationBarTitleDisplayMode { case automatic, inline, large }

extension View {
    func navigationBarTitleDisplayMode(_ mode: NavigationBarTitleDisplayMode) -> some View { self }

    func fullScreenCover<C: View>(isPresented: Binding<Bool>,
                                  @ViewBuilder content: @escaping () -> C) -> some View {
        sheet(isPresented: isPresented, content: content)
    }

    func fullScreenCover<Item: Identifiable, C: View>(item: Binding<Item?>,
                                                      @ViewBuilder content: @escaping (Item) -> C) -> some View {
        sheet(item: item, content: content)
    }
}

// MARK: 工具栏位置：iOS 的 navigationBarTrailing/Leading 在 Mac 上映射到窗口工具栏

extension ToolbarItemPlacement {
    static var navigationBarTrailing: ToolbarItemPlacement { .primaryAction }
    static var navigationBarLeading: ToolbarItemPlacement { .navigation }
}

// MARK: .listStyle(.insetGrouped)

extension ListStyle where Self == InsetListStyle {
    /// iOS 的 .insetGrouped：Mac 上映射到 .inset
    static var insetGrouped: InsetListStyle { .inset }
}

// MARK: 剪贴板（iOS 源码里 UIPasteboard.general.string = ...）

final class UIPasteboard {
    static let general = UIPasteboard()
    private init() {}

    var string: String? {
        get { NSPasteboard.general.string(forType: .string) }
        set {
            NSPasteboard.general.clearContents()
            if let v = newValue { NSPasteboard.general.setString(v, forType: .string) }
        }
    }
}

// MARK: 触感反馈（Mac 上用触控板反馈，没有就静默）

enum UIKitFeedback {
    static func impact(_ style: Int) {
        NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
    }
}

// MARK: 主线程便捷（iOS 源码常用 UIApplication 判断前后台，这里不需要）

extension NSApplication {
    static var sharedIfAvailable: NSApplication? { NSApp }
}

// MARK: 视图修饰符补齐

extension View {
    /// iOS 的 .searchable(placement: .navigationBarDrawer(...))：Mac 上直接用默认位置
    func searchableNavigationDrawer(text: Binding<String>, prompt: String) -> some View {
        self.searchable(text: text, prompt: prompt)
    }
}

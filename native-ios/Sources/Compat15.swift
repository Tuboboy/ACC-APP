import SwiftUI

#if os(iOS)
import UIKit
#endif

// MARK: - iOS 15 兼容层（15 ~ 27 单包）
//
// 设计约定（很重要，别破坏）：
// 1. iOS 16 及以上一律直接调用原生 API，**不额外包 AnyView / Group / 自定义容器**，
//    保证视图类型树、转场动画、滚动性能与改造前完全一致。
// 2. 只有 iOS 15 走降级分支：能等价就等价，不能等价（半屏 sheet、文字选择等）就退化成无害行为。
// 3. 所有封装都是「同签名替换」，调用点只改名字，不改语义。

// MARK: 导航容器
// iOS 16+ 用 NavigationStack；iOS 15 只能用 NavigationView，且必须强制 .stack
// 否则 iPad 上会退化成左右分栏（本项目 iPad 是整页推入的设计）。
struct AccNavStack<Content: View>: View {
    @ViewBuilder var content: () -> Content

    var body: some View {
        #if os(macOS)
        // Mac 不用 NavigationStack：它会在页面顶部留一条 47.5pt 的「标题 + 分割线」带
        //（macOS 26 里表现为 NSScrollPocket 的滚动口袋），去掉后页面才能顶到卡片顶端。
        // 需要「点进去看下一层」的地方改用 AccPushLink，由 MacPushHost 自己管一层栈。
        MacPushHost { content() }
        #else
        if #available(iOS 16.0, *) {
            NavigationStack { content() }
        } else {
            NavigationView { content() }
                .navigationViewStyle(.stack)
        }
        #endif
    }
}

#if os(macOS)
/// Mac 上替代 NavigationStack 的一层极简栈：只负责「点一行 → 换页 → 返回」，
/// 不画任何导航栏，所以页面从顶端开始，也和自绘窗顶 / 弹层卡片是一体的。
@MainActor
final class MacPushStack: ObservableObject {
    @Published var pages: [AnyView] = []

    func push<V: View>(_ v: V) { pages.append(AnyView(v)) }
    func pop() { if !pages.isEmpty { pages.removeLast() } }
}

private struct MacPushStackKey: EnvironmentKey {
    static let defaultValue: MacPushStack? = nil
}

extension EnvironmentValues {
    var macPushStack: MacPushStack? {
        get { self[MacPushStackKey.self] }
        set { self[MacPushStackKey.self] = newValue }
    }
}

struct MacPushHost<Content: View>: View {
    @ViewBuilder var content: () -> Content
    @StateObject private var stack = MacPushStack()

    var body: some View {
        ZStack {
            if stack.pages.isEmpty {
                content()
            } else {
                VStack(spacing: 0) {
                    HStack(spacing: 0) {
                        Button {
                            stack.pop()
                        } label: {
                            HStack(spacing: 4) {
                                Image(systemName: "chevron.left")
                                    .font(.system(size: 12, weight: .semibold))
                                Text("返回")
                                    .font(.system(size: 13))
                            }
                            .padding(.vertical, 4)
                            .padding(.horizontal, 6)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .foregroundStyle(Color.accentColor)
                        Spacer(minLength: 0)
                    }
                    .padding(.horizontal, 12)
                    .padding(.top, 10)
                    .padding(.bottom, 4)
                    stack.pages.last
                }
            }
        }
        .environment(\.macPushStack, stack)
    }
}
#endif

/// Mac 上的 NavigationLink 替代：iOS 保持原生 NavigationLink，Mac 走 MacPushHost 的栈
struct AccPushLink<Label: View, Destination: View>: View {
    @ViewBuilder var destination: () -> Destination
    @ViewBuilder var label: () -> Label
    #if os(macOS)
    @Environment(\.macPushStack) private var macStack
    #endif

    var body: some View {
        #if os(macOS)
        Button {
            Haptics.light()
            macStack?.push(destination())
        } label: {
            label().contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        #else
        NavigationLink { destination() } label: { label() }
        #endif
    }
}

// MARK: 半屏档位
enum AccDetent: Hashable {
    case medium
    case large
    case height(CGFloat)
    case fraction(CGFloat)

    @available(iOS 16.0, macOS 13.0, *)
    var system: PresentationDetent {
        switch self {
        case .medium: return .medium
        case .large: return .large
        case .height(let h): return .height(h)
        case .fraction(let f): return .fraction(f)
        }
    }
}

struct AccDetentsModifier: ViewModifier {
    let detents: [AccDetent]

    @ViewBuilder
    func body(content: Content) -> some View {
        #if os(iOS)
        if #available(iOS 16.0, *) {
            content.presentationDetents(Set(detents.map { $0.system }))
        } else {
            content
        }
        #else
        content
        #endif
    }
}

// MARK: 拖拽指示条（15 无此能力，隐藏/显示都不影响布局）
struct AccDragIndicatorModifier: ViewModifier {
    @ViewBuilder
    func body(content: Content) -> some View {
        #if os(iOS)
        if #available(iOS 16.0, *) {
            content.presentationDragIndicator(.visible)
        } else {
            content
        }
        #else
        content
        #endif
    }
}

// MARK: 隐藏导航条背景 / 导航条本身
struct AccHideNavBarModifier: ViewModifier {
    @ViewBuilder
    func body(content: Content) -> some View {
        #if os(iOS)
        if #available(iOS 16.0, *) {
            content.toolbar(.hidden, for: .navigationBar)
        } else {
            content.navigationBarHidden(true)
        }
        #else
        content
        #endif
    }
}

struct AccHideNavBarBGModifier: ViewModifier {
    @ViewBuilder
    func body(content: Content) -> some View {
        #if os(iOS)
        if #available(iOS 16.0, *) {
            content.toolbarBackground(.hidden, for: .navigationBar)
        } else {
            content // iOS 15 由 AccLegacyAppearance 在启动时把导航条背景设成透明
        }
        #else
        content
        #endif
    }
}

struct AccShowTabBarModifier: ViewModifier {
    @ViewBuilder
    func body(content: Content) -> some View {
        #if os(iOS)
        if #available(iOS 16.0, *) {
            content.toolbar(.visible, for: .tabBar)
        } else {
            content
        }
        #else
        content
        #endif
    }
}

// MARK: 列表 / 滚动区背景透明
struct AccClearScrollBackgroundModifier: ViewModifier {
    @ViewBuilder
    func body(content: Content) -> some View {
        if #available(iOS 16.0, macOS 13.0, *) {
            content.scrollContentBackground(.hidden)
        } else {
            #if os(iOS)
            content.background(AccScrollBackgroundClearer())
            #else
            content
            #endif
        }
    }
}

#if os(iOS)
/// iOS 15 没有 scrollContentBackground，只能顺着父视图找到底层的 UIScrollView 把背景刷透明。
struct AccScrollBackgroundClearer: UIViewRepresentable {
    final class Probe: UIView {
        override func didMoveToWindow() {
            super.didMoveToWindow()
            DispatchQueue.main.async { [weak self] in
                var cur = self?.superview
                var guard_ = 0
                while let v = cur, guard_ < 12 {
                    if let sv = v as? UIScrollView {
                        sv.backgroundColor = .clear
                        if let tv = sv as? UITableView { tv.backgroundView = nil }
                    }
                    cur = v.superview
                    guard_ += 1
                }
            }
        }
    }

    func makeUIView(context: Context) -> UIView { Probe() }
    func updateUIView(_ uiView: UIView, context: Context) {}
}
#endif

// MARK: 滚动时收键盘 / 文字可选中 / 内容边距（15 无对等能力，退化为无害）
struct AccScrollDismissKeyboardModifier: ViewModifier {
    @ViewBuilder
    func body(content: Content) -> some View {
        #if os(iOS)
        if #available(iOS 16.0, *) {
            content.scrollDismissesKeyboard(.immediately)
        } else {
            content
        }
        #else
        content
        #endif
    }
}

struct AccTextSelectionModifier: ViewModifier {
    @ViewBuilder
    func body(content: Content) -> some View {
        if #available(iOS 15.0, macOS 12.0, *) {
            content.textSelection(.enabled)
        } else {
            content
        }
    }
}

struct AccHideScrollIndicatorsModifier: ViewModifier {
    @ViewBuilder
    func body(content: Content) -> some View {
        #if os(iOS)
        if #available(iOS 16.0, *) {
            content.scrollIndicators(.hidden)
        } else {
            content
        }
        #else
        content
        #endif
    }
}

struct AccContentMarginsTop0Modifier: ViewModifier {
    @ViewBuilder
    func body(content: Content) -> some View {
        #if os(iOS)
        if #available(iOS 17.0, *) {
            content.contentMargins(.top, 0, for: .scrollContent)
        } else {
            content
        }
        #else
        content
        #endif
    }
}

// MARK: 弹层背景色
struct AccPresentationBGModifier<B: View>: ViewModifier {
    let bg: () -> B

    @ViewBuilder
    func body(content: Content) -> some View {
        #if os(iOS)
        if #available(iOS 16.4, *) {
            content.presentationBackground { bg() }
        } else {
            content
        }
        #else
        content
        #endif
    }
}

// MARK: 标签行（值右对齐）
// iOS 16+ 直接用 LabeledContent，排版与现在一模一样；15 手写等价行。
struct AccLabeledContent: View {
    private let label: String
    private let value: String

    init(_ label: String, value: String) {
        self.label = label
        self.value = value
    }

    var body: some View {
        if #available(iOS 16.0, macOS 13.0, *) {
            LabeledContent(label, value: value)
        } else {
            HStack(spacing: 12) {
                Text(label)
                Spacer(minLength: 12)
                Text(value)
                    .foregroundColor(.secondary)
                    .multilineTextAlignment(.trailing)
            }
        }
    }
}

// MARK: 统一的调用点入口
extension View {
    func accDetents(_ detents: [AccDetent]) -> some View {
        modifier(AccDetentsModifier(detents: detents))
    }

    func accDragIndicator() -> some View {
        modifier(AccDragIndicatorModifier())
    }

    func accHideNavBar() -> some View {
        modifier(AccHideNavBarModifier())
    }

    func accHideNavBarBG() -> some View {
        modifier(AccHideNavBarBGModifier())
    }

    func accShowTabBar() -> some View {
        modifier(AccShowTabBarModifier())
    }

    func accClearScrollBackground() -> some View {
        modifier(AccClearScrollBackgroundModifier())
    }

    func accScrollDismissKeyboard() -> some View {
        modifier(AccScrollDismissKeyboardModifier())
    }

    func accTextSelection() -> some View {
        modifier(AccTextSelectionModifier())
    }

    func accHideScrollIndicators() -> some View {
        modifier(AccHideScrollIndicatorsModifier())
    }

    func accContentMarginsTop0() -> some View {
        modifier(AccContentMarginsTop0Modifier())
    }

    func accPresentationBackground<B: View>(@ViewBuilder _ bg: @escaping () -> B) -> some View {
        modifier(AccPresentationBGModifier(bg: bg))
    }
}


// MARK: 多行输入框（axis: .vertical 是 iOS 16 才有）
struct AccVertTextField: View {
    private let title: String
    @Binding private var text: String
    private let minLines: Int
    private let maxLines: Int

    init(title: String, text: Binding<String>, minLines: Int = 1, maxLines: Int = 4) {
        self.title = title
        self._text = text
        self.minLines = minLines
        self.maxLines = maxLines
    }

    var body: some View {
        if #available(iOS 16.0, macOS 13.0, *) {
            TextField(title, text: $text, axis: .vertical)
                .lineLimit(minLines...maxLines)
        } else {
            TextField(title, text: $text)
                .lineLimit(maxLines)
        }
    }
}

// MARK: 字重（View.fontWeight 是 iOS 16 才有）
extension View {
    @ViewBuilder
    func accFontWeight(_ weight: Font.Weight?) -> some View {
        if #available(iOS 16.0, macOS 13.0, *) {
            self.fontWeight(weight)
        } else {
            self
        }
    }
}


// MARK: 上圆角下直角的卡片底（UnevenRoundedRectangle 是 iOS 16 才有）
struct AccTopRoundedShape: Shape {
    let radius: CGFloat

    func path(in rect: CGRect) -> Path {
        var p = Path()
        let r = min(radius, min(rect.width, rect.height) / 2)
        p.move(to: CGPoint(x: rect.minX, y: rect.maxY))
        p.addLine(to: CGPoint(x: rect.minX, y: rect.minY + r))
        p.addQuadCurve(to: CGPoint(x: rect.minX + r, y: rect.minY),
                       control: CGPoint(x: rect.minX, y: rect.minY))
        p.addLine(to: CGPoint(x: rect.maxX - r, y: rect.minY))
        p.addQuadCurve(to: CGPoint(x: rect.maxX, y: rect.minY + r),
                       control: CGPoint(x: rect.maxX, y: rect.minY))
        p.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
        p.closeSubpath()
        return p
    }
}

struct AccTopRoundedFill<S: ShapeStyle>: View {
    let radius: CGFloat
    let style: S

    var body: some View {
        if #available(iOS 16.0, macOS 13.0, *) {
            UnevenRoundedRectangle(topLeadingRadius: radius, topTrailingRadius: radius, style: .continuous)
                .fill(style)
        } else {
            AccTopRoundedShape(radius: radius).fill(style)
        }
    }
}


// MARK: 菜单按钮样式（ButtonMenuStyle 是 iOS 16 才有）
extension View {
    @ViewBuilder
    func accButtonMenuStyle() -> some View {
        if #available(iOS 16.0, macOS 13.0, *) {
            self.menuStyle(.button)
        } else {
            self
        }
    }
}

// MARK: iOS 15 启动时的外观补齐
enum AccLegacyAppearance {
    static func applyIfNeeded() {
        #if os(iOS)
        guard #unavailable(iOS 16.0) else { return }
        let nav = UINavigationBarAppearance()
        nav.configureWithTransparentBackground()
        nav.shadowColor = .clear
        UINavigationBar.appearance().standardAppearance = nav
        UINavigationBar.appearance().compactAppearance = nav
        UINavigationBar.appearance().scrollEdgeAppearance = nav
        #endif
    }
}

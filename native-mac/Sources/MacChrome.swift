import SwiftUI
import AppKit

// MARK: - 无边框自绘窗顶
//
// 去掉 macOS 原生标题栏，窗口内容直接铺满整块（.fullSizeContentView + 隐藏系统红绿灯），
// 顶部这一条由我们自己画：左侧三颗圆点（关 / 最小化 / 缩放）、中间可拖动的空白区。

/// 窗顶拖动条：直接挂在窗口内容视图最上层，只有中间一条接收鼠标，左右留出红绿灯和刷新按钮
final class MacDragStripView: NSView {
    override var mouseDownCanMoveWindow: Bool { true }

    override func mouseDown(with event: NSEvent) {
        if event.clickCount == 2 {
            window?.zoom(nil)
        } else {
            window?.performDrag(with: event)
        }
    }

    /// 命中范围之外的点击一律放行给下面的界面
    override func hitTest(_ point: NSPoint) -> NSView? {
        bounds.contains(convert(point, from: superview)) ? self : nil
    }
}

struct MacChromeBar: View {
    /// 主界面用品牌渐变底，登录小窗是白底，用浅色底
    var branded: Bool = true
    /// 主界面右上角的刷新（网页版模式下隐藏）
    var showRefresh: Bool = false
    var onRefresh: (() -> Void)?

    var body: some View {
        ZStack {
            HStack(spacing: 0) {
                MacTrafficLights(branded: branded)
                    .padding(.leading, 14)

                Spacer(minLength: 0)

                if showRefresh, let onRefresh {
                    Button {
                        onRefresh()
                    } label: {
                        Image(systemName: "arrow.clockwise")
                            .font(.system(size: 11.5, weight: .semibold))
                            .frame(width: 26, height: 22)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(branded ? Color.white.opacity(0.75) : Color.secondary)
                    .help("刷新站点引擎")
                    .padding(.trailing, 12)
                }
            }
        }
        .frame(height: MacChrome.height)
        .frame(maxWidth: .infinity)
        .background {
            if branded {
                ACCBackground()
            } else {
                Color.white
            }
        }
        .overlay(alignment: .bottom) {
            Rectangle()
                .fill(Color.primary.opacity(branded ? 0.10 : 0.06))
                .frame(height: 1)
        }
    }
}

enum MacChrome {
    /// 自绘窗顶高度（登录小窗与主窗口统一）
    static let height: CGFloat = 38
}

// MARK: - 侧栏材质
//
// 以前侧栏铺的是一层 Color.black.opacity(0.16)，压在浅色渐变底上就成了一块灰板，
// 和右侧内容割裂。改用 macOS 原生侧栏材质（.sidebar + withinWindow）：
// 它会把同一窗口里后面的 ACCBackground 拿来做毛玻璃，侧栏与内容天然是同一张底。

struct MacSidebarMaterial: NSViewRepresentable {
    func makeNSView(context: Context) -> NSVisualEffectView {
        let v = NSVisualEffectView()
        v.material = .sidebar
        v.blendingMode = .withinWindow
        v.state = .active
        v.isEmphasized = false
        return v
    }

    func updateNSView(_ v: NSVisualEffectView, context: Context) {
        v.material = .sidebar
        v.blendingMode = .withinWindow
        v.state = .active
    }
}

struct MacTrafficLights: View {
    var branded: Bool = true
    @State private var hover = false

    private let red = Color(red: 1.00, green: 0.37, blue: 0.34)
    private let yellow = Color(red: 0.99, green: 0.74, blue: 0.18)
    private let green = Color(red: 0.16, green: 0.78, blue: 0.25)

    var body: some View {
        HStack(spacing: 8) {
            dot(red, symbol: "xmark") { MacWindowTuner.main()?.performClose(nil) }
                .help("关闭窗口（程序继续在后台运行）")
            dot(yellow, symbol: "minus") { MacWindowTuner.main()?.miniaturize(nil) }
                .help("最小化")
            dot(green, symbol: "arrow.up.left.and.arrow.down.right") {
                MacWindowTuner.main()?.zoom(nil)
            }
            .help("缩放")
        }
        .onHover { hover = $0 }
    }

    private func dot(_ color: Color, symbol: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            ZStack {
                Circle()
                    .fill(color)
                    .overlay(Circle().strokeBorder(Color.black.opacity(branded ? 0.14 : 0.10), lineWidth: 0.5))
                if hover {
                    Image(systemName: symbol)
                        .font(.system(size: 7, weight: .black))
                        .foregroundStyle(Color.black.opacity(0.55))
                }
            }
            .frame(width: 12, height: 12)
            .contentShape(Circle().inset(by: -3))
        }
        .buttonStyle(.plain)
    }
}

/// Mac 上的「App 图标」弹层：复用 iOS 的图标网格，去掉节日皮肤那一块
struct IconPickerSheet: View {

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text("App 图标")
                    .font(.system(size: 14, weight: .semibold))
                Spacer()
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 12)
            .padding(.trailing, 28)   // 右上角留给统一的关闭按钮

            Divider().opacity(0.5)

            AppIconPickerView()
        }
        .frame(width: 560, height: 560)
        .background(Color(nsColor: .windowBackgroundColor))
        .overlay(alignment: .topTrailing) { MacSheetCloseChip().padding(.top, 10) }
    }
}

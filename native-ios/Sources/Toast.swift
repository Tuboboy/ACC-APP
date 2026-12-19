import SwiftUI
#if canImport(UIKit)
import UIKit
#endif

/// 全局浮窗提示（保存成功、删除完成之类），不占页面位置
final class ToastHub: ObservableObject {
    static let shared = ToastHub()
    @Published var text: String?
    private var token = 0

    func show(_ s: String) {
        guard !s.isEmpty else { return }
        // 浮窗挂在自己的穿透窗口上，才能压住 sheet / alert 这些二级弹层
        ToastWindowHost.attach()
        token += 1
        let t = token
        withAnimation(.spring(response: 0.32, dampingFraction: 0.82)) { text = s }
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.2) { [weak self] in
            guard let self = self, self.token == t else { return }
            withAnimation(.easeOut(duration: 0.2)) { self.text = nil }
        }
    }

    func hide() {
        token += 1
        withAnimation(.easeOut(duration: 0.18)) { text = nil }
    }
}

struct ToastLayer: View {
    @ObservedObject private var hub = ToastHub.shared
    /// 距底部的距离（要躲开 Tab 栏）
    var bottom: CGFloat = 110

    var body: some View {
        VStack {
            Spacer()
            if let t = hub.text {
                HStack(spacing: 7) {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 13))
                        .foregroundStyle(.green)
                    Text(t)
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(.primary)
                        .multilineTextAlignment(.leading)
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                .background(.regularMaterial, in: Capsule())
                .overlay(Capsule().strokeBorder(Color.primary.opacity(0.08), lineWidth: 0.5))
                .shadow(color: .black.opacity(0.18), radius: 12, y: 4)
                .padding(.horizontal, 28)
                .padding(.bottom, bottom)
                .transition(.move(edge: .bottom).combined(with: .opacity))
                .onTapGesture { hub.hide() }
            }
        }
        .allowsHitTesting(hub.text != nil)
    }
}


#if canImport(UIKit)
// MARK: - 浮窗窗口（始终在最上层）

/// 只负责显示浮窗、不接收点击的透明窗口；层级压在弹层之上
private final class PassthroughWindow: UIWindow {
    override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? { nil }
}

enum ToastWindowHost {
    private static var window: UIWindow?

    /// 首次用浮窗时创建；场景未就绪（启动瞬间）会静默跳过，下次再试
    static func attach() {
        if let w = window, w.windowScene != nil { return }
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        guard let scene = scenes.first(where: { $0.activationState == .foregroundActive }) ?? scenes.first else { return }
        let w = PassthroughWindow(windowScene: scene)
        w.windowLevel = .alert + 1
        w.backgroundColor = .clear
        w.isUserInteractionEnabled = false
        let host = UIHostingController(rootView: ToastLayer(bottom: 118))
        host.view.backgroundColor = .clear
        w.rootViewController = host
        w.isHidden = false
        window = w
    }
}

#else
enum ToastWindowHost { static func attach() {} }
#endif

import SwiftUI

/// 全局浮窗提示（保存成功、删除完成之类），不占页面位置
final class ToastHub: ObservableObject {
    static let shared = ToastHub()
    @Published var text: String?
    private var token = 0

    func show(_ s: String) {
        guard !s.isEmpty else { return }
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

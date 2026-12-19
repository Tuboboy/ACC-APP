import SwiftUI

// MARK: - 保存反馈（统一交互：浮条 + 震动 + 按钮进度/对勾）

/// 一条反馈：text 为内容，ok 决定成功/失败样式
struct FlashItem: Identifiable, Equatable {
    let id = UUID()
    let text: String
    let ok: Bool
}

/// 页面级反馈模型：show() 弹浮条、震动、约 2 秒后自动收起
@MainActor
final class FlashModel: ObservableObject {
    @Published var item: FlashItem?
    private var token = 0

    func show(_ text: String, ok: Bool = true) {
        let s = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !s.isEmpty else { return }
        token += 1
        let t = token
        if ok { Haptics.success() } else { Haptics.medium() }
        withAnimation(.spring(response: 0.32, dampingFraction: 0.78)) {
            item = FlashItem(text: s, ok: ok)
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + (ok ? 1.9 : 2.8)) { [weak self] in
            guard let self, self.token == t else { return }
            self.dismiss()
        }
    }

    func dismiss() {
        token += 1
        withAnimation(.easeOut(duration: 0.2)) { item = nil }
    }
}

/// 悬浮提示条：页面顶部胶囊，绿勾成功 / 橙叹号失败，点一下可收起
struct FlashStrip: View {
    @ObservedObject var model: FlashModel

    var body: some View {
        VStack(spacing: 0) {
            if let m = model.item {
                HStack(spacing: 7) {
                    Image(systemName: m.ok ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(m.ok ? Color.green : Color.orange)
                    Text(m.text)
                        .font(.system(size: 13, weight: .medium))
                        .multilineTextAlignment(.leading)
                        .lineLimit(2)
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 9)
                .background(.regularMaterial, in: Capsule())
                .overlay(
                    Capsule().strokeBorder((m.ok ? Color.green : Color.orange).opacity(0.3), lineWidth: 0.8)
                )
                .shadow(color: .black.opacity(0.16), radius: 10, y: 3)
                .padding(.horizontal, 24)
                .transition(.move(edge: .top).combined(with: .opacity).combined(with: .scale(scale: 0.96, anchor: .top)))
                .onTapGesture { model.dismiss() }
            }
            Spacer(minLength: 0)
        }
        .padding(.top, 6)
        .allowsHitTesting(model.item != nil)
    }
}

private struct FlashHostModifier: ViewModifier {
    @ObservedObject var model: FlashModel

    func body(content: Content) -> some View {
        content.overlay(alignment: .top) { FlashStrip(model: model) }
    }
}

extension View {
    /// 在页面顶部挂一条反馈浮条
    func flashHost(_ model: FlashModel) -> some View {
        modifier(FlashHostModifier(model: model))
    }

    /// SettingsStore 的 toast / error 自动转成页面顶部浮条（并清掉 toast，便于重复保存再次提示）
    func settingsFlash(_ store: SettingsStore, flash: FlashModel) -> some View {
        modifier(SettingsFlashModifier(store: store, flash: flash))
    }
}

@MainActor
private struct SettingsFlashModifier: ViewModifier {
    @ObservedObject var store: SettingsStore
    @ObservedObject var flash: FlashModel

    func body(content: Content) -> some View {
        content
            .flashHost(flash)
            .onChange(of: store.toast) { v in
                guard let v = v else { return }
                flash.show(v)
                DispatchQueue.main.async { store.toast = nil }
            }
            .onChange(of: store.error) { v in
                guard let v = v else { return }
                flash.show(v, ok: false)
            }
    }
}

// MARK: - 会转圈的保存按钮

/// 点下 -> 转圈 -> 绿勾“已保存” -> 复原；成功后弹浮条并震动
@MainActor
struct SaveButton: View {
    let title: String
    var success: String
    @ObservedObject var flash: FlashModel
    var role: ButtonRole? = nil
    var enabled: Bool = true
    var busyTitle: String = "保存中…"
    var doneTitle: String = "已保存"
    var failure: String = "保存失败，请重试"
    var flashFailure: Bool = true
    var action: () async -> Bool

    @State private var busy = false
    @State private var done = false

    var body: some View {
        Button(role: role) { fire() } label: {
            HStack(spacing: 8) {
                if busy {
                    ProgressView().controlSize(.small)
                } else if done {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(.green)
                        .transition(.scale.combined(with: .opacity))
                }
                Text(busy ? busyTitle : (done ? doneTitle : title))
                Spacer(minLength: 0)
            }
            .contentShape(Rectangle())
        }
        .disabled(busy || !enabled)
        .animation(.easeInOut(duration: 0.18), value: busy)
        .animation(.spring(response: 0.3, dampingFraction: 0.7), value: done)
    }

    private func fire() {
        guard !busy else { return }
        Haptics.light()
        busy = true
        done = false
        Task { @MainActor in
            let ok = await action()
            busy = false
            if ok {
                done = true
                flash.show(success)
                Task { @MainActor in
                    try? await Task.sleep(nanoseconds: 1_600_000_000)
                    withAnimation(.easeOut(duration: 0.2)) { done = false }
                }
            } else if flashFailure {
                flash.show(failure, ok: false)
            }
        }
    }
}

/// 导航栏里的保存按钮：文字 -> 小转圈 -> 绿勾
@MainActor
struct ToolbarSaveButton: View {
    var title: String = "保存"
    var success: String
    @ObservedObject var flash: FlashModel
    var enabled: Bool = true
    var action: () async -> Bool

    @State private var busy = false
    @State private var done = false

    var body: some View {
        Button {
            guard !busy else { return }
            Haptics.light()
            busy = true
            Task { @MainActor in
                let ok = await action()
                busy = false
                if ok {
                    done = true
                    flash.show(success)
                    Task { @MainActor in
                        try? await Task.sleep(nanoseconds: 1_400_000_000)
                        withAnimation(.easeOut(duration: 0.2)) { done = false }
                    }
                } else {
                    flash.show("保存失败，请重试", ok: false)
                }
            }
        } label: {
            if busy {
                ProgressView().controlSize(.small)
            } else if done {
                Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
            } else {
                Text(title)
            }
        }
        .disabled(busy || !enabled)
    }
}


/// iOS 17 起去掉列表顶部默认留白（16 上保持原样）
private struct ScrollTopTrim: ViewModifier {
    func body(content: Content) -> some View {
        if #available(iOS 17.0, *) {
            content.contentMargins(.top, 0, for: .scrollContent)
        } else {
            content
        }
    }
}

extension View {
    func scrollTopTrim() -> some View { modifier(ScrollTopTrim()) }
}

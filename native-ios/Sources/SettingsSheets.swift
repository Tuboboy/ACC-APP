import SwiftUI

// MARK: - 设置里的二级页统一用卡片弹出（sheet），不再 push

struct SheetHost<Content: View>: View {
    @Environment(\.dismiss) private var dismiss
    @ViewBuilder var content: () -> Content

    var body: some View {
        NavigationStack {
            content()
                .toolbar {
                    ToolbarItem(placement: .navigationBarLeading) {
                        Button("关闭") { dismiss() }
                    }
                }
        }
    }
}

/// 和系统列表行一致的样式：蓝色图标 + 主色文字 + 右侧箭头，点击弹出卡片
struct SheetLink<Content: View>: View {
    let title: String
    let symbol: String
    /// 额外字距：3 字标题在 4 字格里对齐用（如「留言板」）
    var tracking: CGFloat = 0
    @ViewBuilder var content: () -> Content
    @State private var show = false

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: symbol)
                .font(.system(size: 17))
                .frame(width: 24, alignment: .center)
                .foregroundStyle(Color.accentColor)
            Text(title)
                .kerning(tracking)
                .foregroundStyle(.primary)
            Spacer(minLength: 8)
            Image(systemName: "chevron.right")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(.tertiary)
        }
        .contentShape(Rectangle())
        .onTapGesture {
            Haptics.light()
            show = true
        }
        .sheet(isPresented: $show) {
            SheetHost { content() }
        }
    }
}

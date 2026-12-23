import SwiftUI

// MARK: - Mac 二级页（sheet）里的表单样式
//
// 和「参数修改」弹层是同一套视觉：顶部渐变圆角图标 + 标题 + 一句话说明，
// 中间一张圆角白卡，卡里是一行行「左边标题+说明 / 右边定宽圆角输入框」，
// 底部一条分割线加一枚胶囊主按钮。
//
// 为什么不用系统 Form：Mac 上的系统 Form 会把控件横向拉满整窗（900pt 宽），
// 输入框变成一条超长的白条，和 App 自己的卡片语言也对不上。

struct MacSheetHeader: View {
    let icon: String
    let title: String
    var subtitle: String = ""
    var tint: Color = ACCTheme.brand

    var body: some View {
        HStack(spacing: 12) {
            ZStack {
                RoundedRectangle(cornerRadius: 13, style: .continuous)
                    .fill(ACCTheme.brandGradient)
                    .frame(width: 40, height: 40)
                    .accShadow(ACCTheme.brand.opacity(0.28), radius: 9, y: 5)
                Image(systemName: icon)
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(.white)
            }

            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 20, weight: .bold))
                    .foregroundStyle(ACCTheme.ink)
                if !subtitle.isEmpty {
                    Text(subtitle)
                        .font(.system(size: 11))
                        .foregroundStyle(ACCTheme.muted)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(.top, 18)
        .padding(.bottom, 14)
    }
}

/// 卡片里的小标题（如「密码」「用户名」）
struct MacSectionLabel: View {
    let text: String
    var trailing: String = ""

    var body: some View {
        HStack(spacing: 6) {
            Text(text)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(ACCTheme.ink)
            Spacer(minLength: 0)
            if !trailing.isEmpty {
                Text(trailing)
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(ACCTheme.muted)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(ACCTheme.brand.opacity(0.10), in: Capsule())
            }
        }
    }
}

struct MacSheetCard<Content: View>: View {
    @ViewBuilder var content: () -> Content

    var body: some View {
        VStack(spacing: 0) { content() }
            .padding(.horizontal, 14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background {
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .fill(Color(red: 0.964, green: 0.968, blue: 0.976))
            }
    }
}

struct MacFormDivider: View {
    var body: some View {
        Divider().opacity(0.4).padding(.leading, 2)
    }
}

/// 一行表单：左标题（可带说明），右定宽输入框
struct MacFormRow<Field: View>: View {
    let title: String
    var hint: String = ""
    var fieldWidth: CGFloat = 240
    @ViewBuilder var field: () -> Field

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(ACCTheme.ink)
                if !hint.isEmpty {
                    Text(hint)
                        .font(.system(size: 10))
                        .foregroundStyle(ACCTheme.muted)
                        .lineLimit(1)
                }
            }
            Spacer(minLength: 8)
            field()
                .frame(width: fieldWidth, height: 34)
        }
        .padding(.vertical, 10)
    }
}

/// 卡内的提示条（说明 / 报错 / 成功都走这一个，颜色区分）
struct MacNoteBanner: View {
    let text: String
    var icon: String = "info.circle.fill"
    var tone: Color = ACCTheme.brand
    /// 正文颜色：默认灰字（纯说明），报错/成功时传同色更醒目
    var textTone: Color? = nil

    var body: some View {
        HStack(alignment: .top, spacing: 9) {
            Image(systemName: icon)
                .font(.system(size: 12))
                .foregroundStyle(tone.opacity(0.85))
            Text(text)
                .font(.system(size: 11))
                .foregroundStyle(textTone ?? ACCTheme.muted)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(tone.opacity(0.06), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }
}

/// 底部主按钮区（一条淡分割线 + 居中胶囊按钮）
struct MacSheetFooter<Content: View>: View {
    @ViewBuilder var content: () -> Content

    var body: some View {
        VStack(spacing: 0) {
            Divider().opacity(0.35)
            HStack {
                Spacer(minLength: 0)
                content()
                Spacer(minLength: 0)
            }
            .padding(.top, 14)
            .padding(.bottom, 16)
        }
    }
}

struct MacPrimaryButton: View {
    let title: String
    var busy: Bool = false
    var enabled: Bool = true
    var width: CGFloat = 190
    var action: () -> Void

    var body: some View {
        Button {
            guard enabled && !busy else { return }
            action()
        } label: {
            HStack(spacing: 8) {
                if busy { ProgressView().controlSize(.small) }
                Text(title)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(enabled ? Color.white : ACCTheme.muted)
            }
            .frame(width: width, height: 46)
            .background {
                if enabled {
                    Capsule().fill(ACCTheme.buttonGradient)
                } else {
                    Capsule().fill(Color.black.opacity(0.06))
                }
            }
            .accShadow(enabled ? ACCTheme.brand.opacity(0.30) : .clear, radius: 12, y: 6)
        }
        .buttonStyle(.plain)
        .disabled(!enabled || busy)
    }
}

/// 定宽圆角输入框（普通文本 / 密码都走它，保证卡片里对齐一致）
struct MacFieldBox<Content: View>: View {
    @ViewBuilder var content: () -> Content

    var body: some View {
        content()
            .textFieldStyle(.plain)
            .font(.system(size: 14))
            .foregroundStyle(ACCTheme.ink)
            .padding(.horizontal, 10)
            .frame(height: 34)
            .background(Color.white, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .strokeBorder(Color.black.opacity(0.09), lineWidth: 0.8)
            }
    }
}

extension View {
    /// 弹层内容统一收成 560pt 宽的一列并居中，顶部标题、卡片、底部按钮全部对齐这条竖线
    func macSheetColumn() -> some View {
        padding(.horizontal, 20)
            .frame(maxWidth: 600, alignment: .leading)
            .frame(maxWidth: .infinity, alignment: .center)
    }
}


// MARK: - 弹层里的「选文件」列表
//
// SwiftUI 的 List 在 macOS 的 sheet 里既没有固有高度，样式也是 iOS 那套（左侧贴边、
// 行间灰线、大量空白）。这里的几个选表/选报告弹层统一换成卡片行：
// 每行一张圆角卡，选中态是品牌色描边 + 勾，底部是取消 / 主按钮。

enum MacPickTrailing {
    case chevron
    case check(Bool)
}

struct MacPickRow: View {
    let icon: String
    let title: String
    var subtitle: String = ""
    var trailing: MacPickTrailing = .chevron
    let action: () -> Void

    @State private var hovered = false

    private var checked: Bool {
        if case .check(let on) = trailing { return on }
        return false
    }

    var body: some View {
        Button(action: action) {
            HStack(spacing: 12) {
                ZStack {
                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .fill(ACCTheme.brand.opacity(0.10))
                        .frame(width: 30, height: 30)
                    Image(systemName: icon)
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(ACCTheme.brand)
                }

                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(ACCTheme.ink)
                        .lineLimit(1)
                        .truncationMode(.middle)
                    if !subtitle.isEmpty {
                        Text(subtitle)
                            .font(.system(size: 10.5))
                            .foregroundStyle(ACCTheme.muted)
                            .lineLimit(1)
                    }
                }

                Spacer(minLength: 8)

                switch trailing {
                case .chevron:
                    Image(systemName: "chevron.right")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(ACCTheme.muted.opacity(0.55))
                case .check(let on):
                    Image(systemName: on ? "checkmark.circle.fill" : "circle")
                        .font(.system(size: 16, weight: .medium))
                        .foregroundStyle(on ? ACCTheme.brand : ACCTheme.muted.opacity(0.45))
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 9)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(Color.white.opacity(checked ? 1.0 : (hovered ? 0.96 : 0.86)))
            }
            .overlay {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(checked ? ACCTheme.brand.opacity(0.65) : Color.black.opacity(0.07),
                                  lineWidth: checked ? 1.5 : 0.8)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovered = $0 }
    }
}

struct MacPickSheet<Rows: View>: View {
    let icon: String
    let title: String
    var subtitle: String = ""
    var confirmTitle: String = "确定"
    var confirmEnabled: Bool = true
    /// 只浏览不确认的弹层（点行就直接选）
    var hideConfirm: Bool = false
    var height: CGFloat = 500
    var onCancel: () -> Void
    var onConfirm: () -> Void = {}
    var onBrowse: (() -> Void)? = nil
    @ViewBuilder var rows: () -> Rows

    var body: some View {
        VStack(spacing: 0) {
            MacSheetHeader(icon: icon, title: title, subtitle: subtitle)
                .padding(.horizontal, 22)
                .padding(.bottom, 12)

            Divider().opacity(0.35)

            ScrollView {
                VStack(spacing: 8) { rows() }
                    .padding(.horizontal, 22)
                    .padding(.vertical, 14)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            Divider().opacity(0.35)

            HStack(spacing: 10) {
                if let onBrowse {
                    Button {
                        onBrowse()
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: "folder")
                                .font(.system(size: 12, weight: .medium))
                            Text("从「文件」App 选择…")
                                .font(.system(size: 12.5, weight: .medium))
                        }
                        .foregroundStyle(ACCTheme.brand)
                        .padding(.horizontal, 12)
                        .frame(height: 32)
                        .background(Color.white.opacity(0.9), in: Capsule())
                        .overlay(Capsule().strokeBorder(ACCTheme.brand.opacity(0.28), lineWidth: 0.8))
                    }
                    .buttonStyle(.plain)
                }

                Spacer(minLength: 0)

                Button {
                    onCancel()
                } label: {
                    Text("取消")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(ACCTheme.ink)
                        .frame(width: 84, height: 34)
                        .background(Color.white, in: Capsule())
                        .overlay(Capsule().strokeBorder(Color.black.opacity(0.10), lineWidth: 0.8))
                }
                .buttonStyle(.plain)

                if !hideConfirm {
                    MacPrimaryButton(title: confirmTitle,
                                     enabled: confirmEnabled,
                                     width: 120,
                                     action: onConfirm)
                        .scaleEffect(0.92)
                        .frame(width: 120, height: 40)
                }
            }
            .padding(.horizontal, 22)
            .padding(.vertical, 14)
        }
        .frame(width: 700, height: height)
    }
}

import SwiftUI

/// 「关于」：与设置页同一套卡片框架（16pt 边距 + 14pt 分组标题 + 玻璃卡）
/// 原来是系统 `List`：行内边距 20pt、分组标题缩进也不同，和设置页的卡片对不齐。
struct AboutView: View {
    /// 由外层 sheet 传入，用来把弹层高度按内容收（iOS 上 NavigationStack 里的偏好传不出去，只能往外递）
    var hug: Binding<CGFloat>? = nil

    @EnvironmentObject private var app: AppModel
    @ObservedObject private var updates = UpdateCenter.shared
    @Environment(\.openURL) private var openURL

    private var appIcon: UIImage? {
        #if os(macOS)
        // Mac 上直接显示当前生效的 Dock 图标，保证「关于」里看到的和 Dock 里一致
        return MacAppIcon.image(for: AppIconChoice.current) ?? NSImage(named: "AppIcon")
        #else
        return UIImage(named: "AppIcon60x60") ?? UIImage(named: "LaunchMark") ?? UIImage(named: "AppIcon")
        #endif
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 14) {
                heroCard

                card {
                    rowButton(symbol: "github", title: "GitHub 仓库",
                              subtitle: UpdateCenter.repoLabel, mono: true) {
                        Haptics.light()
                        openURL(UpdateCenter.repoURL)
                    }
                    divider
                    rowButton(symbol: "speedometer", title: "镜像访问（国内加速）",
                              subtitle: "gh-proxy.com / github.com/Tuboboy/ACC-APP") {
                        Haptics.light()
                        openURL(URL(string: "https://gh-proxy.com/" + UpdateCenter.repoURL.absoluteString)!)
                    }
                    divider
                    AccPushLink {
                        LicensesView()
                    } label: {
                        rowLabel(symbol: "doc.text", title: "开源许可",
                                 subtitle: "docx-preview · JSZip · SheetJS")
                    }
                    .buttonStyle(.plain)
                }

                footNote
            }
            .padding(.horizontal, 16)
            .padding(.top, 10)
            .padding(.bottom, 28)
            .background {
                GeometryReader { g in
                    Color.clear
                        .onAppear { hug?.wrappedValue = g.size.height }
                        .onChange(of: g.size.height) { hug?.wrappedValue = $0 }
                }
            }
        }
        .accHideScrollIndicators()
        .navigationTitle("关于")
        .navigationBarTitleDisplayMode(.inline)
    }

    // MARK: 组成

    private var heroCard: some View {
        VStack(spacing: 10) {
            Group {
                if let img = appIcon {
                    Image(uiImage: img)
                        .resizable()
                        .scaledToFit()
                } else {
                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                        .fill(Color.accentColor)
                        .overlay(Text("查")
                            .font(.system(size: 30, weight: .bold))
                            .foregroundStyle(.white))
                }
            }
            .frame(width: 84, height: 84)
            #if os(macOS)
            // macOS 图标本身就是圆角带留白的，再套一层圆角会二次裁边
            .shadow(color: .black.opacity(0.12), radius: 10, y: 4)
            #else
            .clipShape(RoundedRectangle(cornerRadius: 19, style: .continuous))
            .shadow(color: .black.opacity(0.12), radius: 10, y: 4)
            #endif

            Text("爱查查")
                .font(.system(size: 19, weight: .semibold))
                .foregroundStyle(ACCTheme.ink)

            Text("电网结算审核的随身核查工具")
                .font(.system(size: 12))
                .foregroundStyle(ACCTheme.muted)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 22)
        .accGlass(radius: 22)
    }

    /// 卡片容器：用户要求不显示「开源」「版本」这类分组小标题，只留卡片本体
    private func card<C: View>(@ViewBuilder _ content: () -> C) -> some View {
        VStack(spacing: 0) { content() }
            .accGlass(radius: 22)
    }

    /// 版本落款：恢复成改造前居中的三行小字（Version / Developed by / Copyright）
    private var footNote: some View {
        VStack(spacing: 6) {
            Text("Version \(updates.currentVersion)（\(updates.currentBuildName)）")
                .font(.system(size: 12, design: .monospaced))
                .foregroundStyle(ACCTheme.muted)
            Text("Developed by TB")
                .font(.system(size: 12))
                .foregroundStyle(ACCTheme.muted.opacity(0.75))
            Text("© 2026 TB.ALL rights reserved")
                .font(.system(size: 12))
                .foregroundStyle(ACCTheme.muted.opacity(0.75))
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 6)
        .padding(.bottom, 4)
    }

    private var divider: some View {
        Divider().opacity(0.5).padding(.leading, 52)
    }

    private func rowButton(symbol: String, title: String, subtitle: String,
                           mono: Bool = false, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            rowLabel(symbol: symbol, title: title, subtitle: subtitle, mono: mono, trailingArrow: true)
        }
        .buttonStyle(.plain)
    }

    private func rowLabel(symbol: String, title: String, subtitle: String,
                          mono: Bool = false, trailingArrow: Bool = false) -> some View {
        HStack(spacing: 12) {
            symbolView(symbol)
            VStack(alignment: .leading, spacing: 3) {
                Text(title).foregroundStyle(ACCTheme.ink)
                Text(subtitle)
                    .font(.system(size: 12, design: mono ? .monospaced : .default))
                    .foregroundStyle(ACCTheme.muted)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
            Spacer(minLength: 8)
            Image(systemName: trailingArrow ? "arrow.up.right" : "chevron.right")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(ACCTheme.muted.opacity(0.5))
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 13)
        .contentShape(Rectangle())
    }

    @ViewBuilder
    private func symbolView(_ symbol: String) -> some View {
        if symbol == "github" {
            Image("GitHubMark")
                .renderingMode(.template)
                .resizable()
                .scaledToFit()
                .frame(width: 20, height: 20)
                .foregroundStyle(ACCTheme.ink)
                .frame(width: 24, alignment: .center)
        } else {
            Image(systemName: symbol)
                .font(.system(size: 16))
                .frame(width: 24, alignment: .center)
                .foregroundStyle(ACCTheme.accent)
        }
    }

}

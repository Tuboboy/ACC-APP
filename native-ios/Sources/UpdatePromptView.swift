import SwiftUI

/// 登录后 / 手动检查发现有新版本时的提示卡片（底部弹出，遮罩不可点穿）
struct UpdatePromptView: View {
    let release: AppRelease
    /// 底部 TabBar 占位，卡片整体抬高，避免压在导航栏上
    var bottomInset: CGFloat = 0
    @ObservedObject var updates = UpdateCenter.shared
    @Environment(\.openURL) private var openURL

    private var icon: UIImage? { UIImage(named: "LaunchMark") }

    var body: some View {
        #if os(macOS)
        macBody
        #else
        phoneBody
        #endif
    }

    #if os(macOS)
    /// Mac 用居中小弹窗（约 460pt 宽），不照搬 iOS 的整条底部卡片
    private var macBody: some View {
        ZStack {
            Color.black.opacity(0.28)
                .ignoresSafeArea()
                .onTapGesture { updates.dismissPrompt() }

            VStack(spacing: 0) {
                HStack(spacing: 12) {
                    Group {
                        if let img = icon {
                            Image(uiImage: img).resizable().scaledToFit()
                        } else {
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .fill(Color.accentColor)
                                .overlay(Image(systemName: "arrow.down.circle.fill").foregroundStyle(.white))
                        }
                    }
                    .frame(width: 40, height: 40)
                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))

                    VStack(alignment: .leading, spacing: 3) {
                        Text("发现新版本")
                            .font(.system(size: 15, weight: .semibold))
                        HStack(spacing: 6) {
                            Text(release.displayVersion)
                                .font(.system(size: 12, weight: .medium))
                                .foregroundStyle(Color.accentColor)
                            if !release.sizeText.isEmpty {
                                Text("· \(release.sizeText)")
                                    .font(.system(size: 12))
                                    .foregroundStyle(.secondary)
                            }
                            Text("当前 v\(updates.currentVersion)（\(updates.currentBuildName)）")
                                .font(.system(size: 12))
                                .foregroundStyle(.tertiary)
                        }
                    }
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, 18)
                .padding(.top, 16)
                .padding(.bottom, 12)

                Divider().opacity(0.6)

                if !release.notes.isEmpty {
                    Text(UpdatePromptView.clean(release.notes))
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                        .lineSpacing(3)
                        .lineLimit(9)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 18)
                        .padding(.vertical, 12)
                }

                macActions
                    .padding(.horizontal, 18)
                    .padding(.top, release.notes.isEmpty ? 16 : 0)
                    .padding(.bottom, 14)

                Divider().opacity(0.6)

                HStack(spacing: 18) {
                    Button("跳过此版本") { Haptics.light(); updates.skipThisVersion() }
                    Button("不再提示") { Haptics.light(); updates.muteForever() }
                    Spacer()
                    Button("稍后") { Haptics.light(); updates.dismissPrompt() }
                }
                .buttonStyle(.plain)
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
                .padding(.horizontal, 18)
                .padding(.vertical, 10)
            }
            .frame(width: 460)
            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(Color.primary.opacity(0.10), lineWidth: 0.8)
            )
            .shadow(color: .black.opacity(0.20), radius: 26, y: 12)
        }
        .onExitCommand { updates.dismissPrompt() }
    }

    @ViewBuilder
    private var macActions: some View {
        if updates.installing || updates.installNote != nil {
            HStack(spacing: 8) {
                ProgressView().scaleEffect(0.7)
                Text(updates.installNote ?? "正在安装…")
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity)
            .frame(height: 34)
        } else if let p = updates.progress {
            VStack(spacing: 6) {
                ProgressView(value: min(1, max(0, p)))
                    .tint(Color.accentColor)
                HStack {
                    Text(p >= 1 ? "下载完成，正在准备安装文件…" : "正在下载 \(Int(p * 100))%")
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                    Spacer()
                    if p < 1 {
                        Button("取消") { Haptics.light(); updates.cancelDownload() }
                            .buttonStyle(.plain)
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
                    }
                }
            }
        } else if updates.downloadedURL != nil {
            VStack(spacing: 8) {
                Button {
                    Haptics.medium()
                    updates.installDownloaded()
                } label: {
                    Text("立即安装并重启")
                        .font(.system(size: 13, weight: .semibold))
                        .frame(maxWidth: .infinity)
                        .frame(height: 34)
                        .background(Color.accentColor, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                        .foregroundStyle(.white)
                }
                .buttonStyle(.plain)
                Text("会替换当前 App（保留登录）并自动重启；失败时用访达打开 dmg 手动安装。")
                    .font(.system(size: 10.5))
                    .foregroundStyle(.tertiary)
                    .multilineTextAlignment(.center)
            }
        } else {
            VStack(spacing: 6) {
                if let err = updates.errorMessage {
                    Text(err)
                        .font(.system(size: 11))
                        .foregroundStyle(Color(red: 0.80, green: 0.30, blue: 0.25))
                        .multilineTextAlignment(.center)
                }
                Button {
                    Haptics.medium()
                    updates.download()
                } label: {
                    Text("立即下载更新")
                        .font(.system(size: 13, weight: .semibold))
                        .frame(maxWidth: .infinity)
                        .frame(height: 34)
                        .background(Color.accentColor, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                        .foregroundStyle(.white)
                }
                .buttonStyle(.plain)
            }
        }
    }
    #endif

    private var phoneBody: some View {
        ZStack(alignment: .bottom) {
            Color.black.opacity(0.34)
                .ignoresSafeArea()
                .onTapGesture { updates.dismissPrompt() }

            VStack(spacing: 0) {
                Capsule()
                    .fill(Color(uiColor: .tertiaryLabel).opacity(0.5))
                    .frame(width: 36, height: 5)
                    .padding(.top, 8)

                HStack(spacing: 12) {
                    Group {
                        if let img = icon {
                            Image(uiImage: img).resizable().scaledToFit()
                        } else {
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .fill(Color.accentColor)
                                .overlay(Image(systemName: "arrow.down.circle.fill").foregroundStyle(.white))
                        }
                    }
                    .frame(width: 48, height: 48)
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))

                    VStack(alignment: .leading, spacing: 3) {
                        Text("发现新版本")
                            .font(.system(size: 16, weight: .semibold))
                        HStack(spacing: 6) {
                            Text(release.displayVersion)
                                .font(.system(size: 13, weight: .medium))
                                .foregroundStyle(Color.accentColor)
                            if !release.sizeText.isEmpty {
                                Text("· \(release.sizeText)")
                                    .font(.system(size: 12))
                                    .foregroundStyle(.secondary)
                            }
                            Text("当前 v\(updates.currentVersion)（\(updates.currentBuildName)）")
                                .font(.system(size: 12))
                                .foregroundStyle(.tertiary)
                        }
                    }
                    Spacer()
                }
                .padding(.horizontal, 20)
                .padding(.top, 14)

                if !release.notes.isEmpty {
                    ScrollView {
                        Text(UpdatePromptView.clean(release.notes))
                            .font(.system(size: 13))
                            .foregroundStyle(.secondary)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .frame(maxHeight: 168)
                    .padding(.horizontal, 20)
                    .padding(.top, 10)
                }

                // 下载进度 / 已下载 / 未开始
                Group {
                    if isInstalling {
                        #if os(macOS)
                        VStack(spacing: 10) {
                            ProgressView().scaleEffect(0.8)
                            Text(updates.installNote ?? "正在安装…")
                                .font(.system(size: 12))
                                .foregroundStyle(.secondary)
                        }
                        .padding(.horizontal, 20)
                        .padding(.top, 16)
                        #endif
                    } else if let p = updates.progress {
                        VStack(spacing: 8) {
                            ProgressView(value: min(1, max(0, p)))
                                .tint(Color.accentColor)
                            HStack {
                                Text(p >= 1 ? "下载完成，正在准备安装文件…" : "正在下载 \(Int(p * 100))%")
                                    .font(.system(size: 12))
                                    .foregroundStyle(.secondary)
                                Spacer()
                                if p < 1 {
                                    Button("取消") {
                                        Haptics.light()
                                        updates.cancelDownload()
                                    }
                                    .font(.system(size: 12))
                                    .foregroundStyle(.secondary)
                                }
                            }
                        }
                        .padding(.horizontal, 20)
                        .padding(.top, 14)
                    } else if updates.downloadedURL != nil {
                        VStack(spacing: 10) {
                            #if os(macOS)
                            Label("更新包已下载并通过校验", systemImage: "checkmark.circle.fill")
                                .font(.system(size: 12))
                                .foregroundStyle(Color(red: 0.12, green: 0.62, blue: 0.35))
                            Button {
                                Haptics.medium()
                                updates.installDownloaded()
                            } label: {
                                Text("立即安装并重启")
                                    .font(.system(size: 15, weight: .semibold))
                                    .frame(maxWidth: .infinity)
                                    .frame(height: 46)
                                    .background(Color.accentColor, in: Capsule())
                                    .foregroundStyle(.white)
                            }
                            .buttonStyle(.plain)
                            Text("会用新版本替换当前 App（登录状态保留）并自动重启。若替换失败，会自动用访达打开 dmg 让你手动拖进「应用程序」。")
                                .font(.system(size: 11))
                                .foregroundStyle(.tertiary)
                                .multilineTextAlignment(.center)
                            #else
                            Label("已保存到「文件 › 爱查查 › 更新」", systemImage: "checkmark.circle.fill")
                                .font(.system(size: 12))
                                .foregroundStyle(Color(red: 0.12, green: 0.62, blue: 0.35))
                            Button {
                                Haptics.medium()
                                updates.shareDownloaded()
                            } label: {
                                Text(release.isTrollPackage ? "分享 / 用 TrollStore 安装" : "分享 / 用签名工具安装")
                                    .font(.system(size: 15, weight: .semibold))
                                    .frame(maxWidth: .infinity)
                                    .frame(height: 46)
                                    .background(Color.accentColor, in: Capsule())
                                    .foregroundStyle(.white)
                            }
                            .buttonStyle(.plain)
                            Text(release.isTrollPackage
                                 ? "tipa 用 TrollStore 打开安装；自签版证书需勾选 App Group（group.com.acc.tb），否则分享扩展不可用。"
                                 : "未签名 ipa 需要 LCSign / Sideloadly 签名后才能安装，签名时选「覆盖安装」即可保留登录状态；证书需勾选 App Group（group.com.acc.tb），否则分享扩展不可用。")
                                .font(.system(size: 11))
                                .foregroundStyle(.tertiary)
                                .multilineTextAlignment(.center)
                            #endif
                        }
                        .padding(.horizontal, 20)
                        .padding(.top, 14)
                    } else {
                        if let err = updates.errorMessage {
                            Text(err)
                                .font(.system(size: 12))
                                .foregroundStyle(Color(red: 0.80, green: 0.30, blue: 0.25))
                                .multilineTextAlignment(.center)
                                .padding(.horizontal, 8)
                                .padding(.bottom, 4)
                        }

                        Button {
                            Haptics.medium()
                            updates.download()
                        } label: {
                            Text("立即下载更新")
                                .font(.system(size: 16, weight: .semibold))
                                .frame(maxWidth: .infinity)
                                .frame(height: 48)
                                .background(Color.accentColor, in: Capsule())
                                .foregroundStyle(.white)
                        }
                        .buttonStyle(.plain)
                        .padding(.horizontal, 20)
                        .padding(.top, 16)
                    }
                }

                HStack(spacing: 22) {
                    Button("跳过此版本") {
                        Haptics.light()
                        updates.skipThisVersion()
                    }
                    Button("不再提示") {
                        Haptics.light()
                        updates.muteForever()
                    }
                    Button("稍后") {
                        Haptics.light()
                        updates.dismissPrompt()
                    }
                }
                .font(.system(size: 13))
                .foregroundStyle(.secondary)
                .padding(.top, 14)

                #if !os(macOS)
                Button {
                    Haptics.light()
                    if let d = release.directURL {
                        openURL(URL(string: "https://gh-proxy.com/" + d.absoluteString)!)
                    }
                } label: {
                    Text("改用浏览器打开下载页")
                        .font(.system(size: 12))
                        .foregroundStyle(Color.accentColor)
                }
                .buttonStyle(.plain)
                .padding(.top, 10)
                #endif
                Spacer().frame(height: 22)
            }
            .padding(.bottom, bottomInset)
            .background(
                AccTopRoundedFill(radius: 24, style: Color(uiColor: .secondarySystemGroupedBackground))
                    // 卡片底色一直铺到屏幕最底，Home 指示条区域不再留白
                    .ignoresSafeArea(edges: .bottom)
            )
            .padding(.bottom, -1)
        }
    }

    /// macOS 正在挂载 / 替换 App（iOS 恒为 false）
    private var isInstalling: Bool {
        #if os(macOS)
        return updates.installing || updates.installNote != nil
        #else
        return false
        #endif
    }

    /// Release 说明里去掉 Markdown 装饰符号，纯文本更好读
    static func clean(_ s: String) -> String {
        s.replacingOccurrences(of: "native-unsigned", with: "ios-unsigned")
            .replacingOccurrences(of: "-native", with: "")
            .replacingOccurrences(of: "### ", with: "")
            .replacingOccurrences(of: "**", with: "")
            .replacingOccurrences(of: "`", with: "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

import SwiftUI

/// 「关于」：像主流 App 那样一屏到底——图标、名称、版本、仓库、版权
struct AboutView: View {
    @EnvironmentObject private var app: AppModel
    @ObservedObject private var updates = UpdateCenter.shared
    @Environment(\.openURL) private var openURL
    @Environment(\.dismiss) private var dismiss

    private var appIcon: UIImage? {
        UIImage(named: "AppIcon60x60") ?? UIImage(named: "LaunchMark") ?? UIImage(named: "AppIcon")
    }

    var body: some View {
        List {
            Section {
                VStack(spacing: 10) {
                    Group {
                        if let img = appIcon {
                            Image(uiImage: img)
                                .resizable()
                                .scaledToFit()
                        } else {
                            RoundedRectangle(cornerRadius: 18, style: .continuous)
                                .fill(Color.accentColor)
                                .overlay(Text("查").font(.system(size: 30, weight: .bold)).foregroundStyle(.white))
                        }
                    }
                    .frame(width: 84, height: 84)
                    .clipShape(RoundedRectangle(cornerRadius: 19, style: .continuous))
                    .shadow(color: .black.opacity(0.12), radius: 10, y: 4)

                    Text("爱查查")
                        .font(.system(size: 19, weight: .semibold))
                    Text("电网结算审核的随身核查工具")
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 12)
                .listRowBackground(Color.clear)
            }

            Section {
                Button {
                    Haptics.light()
                    openURL(UpdateCenter.repoURL)
                } label: {
                    HStack(spacing: 12) {
                        Image("GitHubMark")
                            .renderingMode(.template)
                            .resizable()
                            .scaledToFit()
                            .frame(width: 20, height: 20)
                            .foregroundStyle(.primary)
                        VStack(alignment: .leading, spacing: 3) {
                            Text("GitHub 仓库").foregroundStyle(.primary)
                            Text(UpdateCenter.repoLabel)
                                .font(.system(size: 12, design: .monospaced))
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        Image(systemName: "arrow.up.right")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(.tertiary)
                    }
                }
                .buttonStyle(.plain)

                Button {
                    Haptics.light()
                    openURL(URL(string: "https://gh-proxy.com/" + UpdateCenter.repoURL.absoluteString)!)
                } label: {
                    HStack(spacing: 12) {
                        Image(systemName: "speedometer")
                            .font(.system(size: 16))
                            .frame(width: 20)
                            .foregroundStyle(Color.accentColor)
                        VStack(alignment: .leading, spacing: 3) {
                            Text("镜像访问（国内加速）").foregroundStyle(.primary)
                            Text("gh-proxy.com / github.com/Tuboboy/ACC-APP")
                                .font(.system(size: 12))
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        Image(systemName: "arrow.up.right")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(.tertiary)
                    }
                }
                .buttonStyle(.plain)
                NavigationLink {
                    LicensesView()
                } label: {
                    HStack(spacing: 12) {
                        Image(systemName: "doc.text")
                            .font(.system(size: 15))
                            .frame(width: 20)
                            .foregroundStyle(Color.accentColor)
                        VStack(alignment: .leading, spacing: 3) {
                            Text("开源许可").foregroundStyle(.primary)
                            Text("docx-preview · JSZip · SheetJS")
                                .font(.system(size: 12))
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                    }
                }
            } header: {
                Text("开源")
            }

            Section {
                VStack(spacing: 6) {
                    Text("Version \(updates.currentVersion)（\(updates.currentBuild)）")
                        .font(.system(size: 12, design: .monospaced))
                        .foregroundStyle(.secondary)
                    Text("Developed by TB")
                        .font(.system(size: 12))
                        .foregroundStyle(.tertiary)
                    Text("© 2026 TB.ALL rights reserved")
                        .font(.system(size: 12))
                        .foregroundStyle(.tertiary)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 10)
                .listRowBackground(Color.clear)
                .listRowSeparator(.hidden)
            }

        }
        .navigationTitle("关于")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) {
                Button("关闭") { dismiss() }
            }
        }
        #if os(iOS)
        .toolbar(.visible, for: .tabBar)
        #endif
        .safeAreaInset(edge: .bottom, spacing: 0) {
            Color.clear.frame(height: 18)
        }
    }
}

// MARK: - 直接嵌在「设置」页里的关于信息（不再单独开页）

struct AboutInline: View {
    @ObservedObject private var updates = UpdateCenter.shared
    @Environment(\.openURL) private var openURL

    private var appIcon: UIImage? {
        UIImage(named: "AppIcon60x60") ?? UIImage(named: "LaunchMark") ?? UIImage(named: "AppIcon")
    }

    var body: some View {
        Group {
            Section {
                HStack(spacing: 12) {
                    Group {
                        if let img = appIcon {
                            Image(uiImage: img).resizable().scaledToFit()
                        } else {
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .fill(Color.accentColor)
                                .overlay(Text("查").font(.system(size: 18, weight: .bold)).foregroundStyle(.white))
                        }
                    }
                    .frame(width: 48, height: 48)
                    .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))

                    VStack(alignment: .leading, spacing: 3) {
                        Text("爱查查").font(.system(size: 16, weight: .semibold))
                        Text("电网结算审核的随身核查工具")
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
                        Text("Version \(updates.currentVersion)（\(updates.currentBuild)）")
                            .font(.system(size: 11, design: .monospaced))
                            .foregroundStyle(.tertiary)
                    }
                }
                .padding(.vertical, 4)
            } header: {
                Text("关于")
            }

            Section {
                Button {
                    Haptics.light()
                    openURL(UpdateCenter.repoURL)
                } label: {
                    HStack(spacing: 12) {
                        Image(systemName: "chevron.left.forwardslash.chevron.right")
                            .font(.system(size: 15))
                            .frame(width: 24)
                            .foregroundStyle(Color.accentColor)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("GitHub 仓库").foregroundStyle(.primary)
                            Text(UpdateCenter.repoLabel)
                                .font(.system(size: 11, design: .monospaced))
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        Image(systemName: "arrow.up.right")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(.tertiary)
                    }
                }
                .buttonStyle(.plain)

                Button {
                    Haptics.light()
                    if let u = URL(string: "https://gh-proxy.com/" + UpdateCenter.repoURL.absoluteString) {
                        openURL(u)
                    }
                } label: {
                    HStack(spacing: 12) {
                        Image(systemName: "speedometer")
                            .font(.system(size: 15))
                            .frame(width: 24)
                            .foregroundStyle(Color.accentColor)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("镜像访问（国内加速）").foregroundStyle(.primary)
                            Text("gh-proxy.com").font(.system(size: 11, design: .monospaced)).foregroundStyle(.secondary)
                        }
                        Spacer()
                        Image(systemName: "arrow.up.right")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(.tertiary)
                    }
                }
                .buttonStyle(.plain)
                NavigationLink {
                    LicensesView()
                } label: {
                    HStack(spacing: 12) {
                        Image(systemName: "doc.text")
                            .font(.system(size: 15))
                            .frame(width: 24)
                            .foregroundStyle(Color.accentColor)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("开源许可").foregroundStyle(.primary)
                            Text("docx-preview · JSZip · SheetJS")
                                .font(.system(size: 11))
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                    }
                }
            } header: {
                Text("开源")
            }

            Section {
                Text("Developed by TB")
                    .font(.system(size: 12))
                    .foregroundStyle(.tertiary)
                Text("© 2026 TB.ALL rights reserved")
                    .font(.system(size: 12))
                    .foregroundStyle(.tertiary)
            }
        }
    }
}

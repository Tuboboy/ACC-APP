import SwiftUI

/// 底部 Tab 的第三个：原生「设置」
struct SettingsView: View {
    @EnvironmentObject private var app: AppModel
    @ObservedObject private var web = WebController.shared
    @ObservedObject private var updates = UpdateCenter.shared
    @State private var confirmLogout = false

    var body: some View {
        NavigationStack {
            List {
                Section {
                    HStack(spacing: 12) {
                        ZStack {
                            Circle()
                                .fill(Color.accentColor.opacity(0.14))
                                .frame(width: 40, height: 40)
                            Text(String((app.sessionName.isEmpty ? "客" : app.sessionName).prefix(1)))
                                .font(.system(size: 17, weight: .semibold))
                                .foregroundStyle(Color.accentColor)
                        }
                        VStack(alignment: .leading, spacing: 2) {
                            Text(app.sessionName.isEmpty ? "已登录" : app.sessionName)
                                .font(.system(size: 16, weight: .medium))
                            Text(app.baseLabel)
                                .font(.system(size: 11, design: .monospaced))
                                .foregroundStyle(.secondary)
                        }
                    }
                    .padding(.vertical, 2)
                }

                Section {
                    NavigationLink {
                        GlobalSettingsView()
                    } label: {
                        Label("全局设置", systemImage: "slider.horizontal.3")
                    }
                    row("全局设置（网页版）", "safari", "公告文本、账号增删、访问记录、图标上传") { app.openPanel("btnNotice") }
                    row("网页版（完整功能）", "rectangle.on.rectangle", "原生界面暂未覆盖的表单，从这里进网页完成") {
                        app.webMode = true
                    }
                } header: {
                    Text("站点管理")
                }

                Section {
                    row("连接诊断", "antenna.radiowaves.left.and.right", "检测服务器与接口连通性") { app.openPanel("btnDiagTop") }
                    row("更新日志", "clock.arrow.circlepath", nil) { app.openPanel("btnChgLog") }
                    row("操作日志", "list.bullet.clipboard", nil) { app.openPanel("btnOpLog") }
                    row("留言板", "text.bubble", nil) { app.openPanel("btnBoard") }
                } header: {
                    Text("诊断与记录")
                }

                Section {
                    Button {
                        Haptics.light()
                        web.reload()
                    } label: {
                        Label("刷新当前页面", systemImage: "arrow.clockwise")
                    }
                    Button(role: .destructive) {
                        Haptics.light()
                        confirmLogout = true
                    } label: {
                        Label("退出登录", systemImage: "rectangle.portrait.and.arrow.right")
                    }
                }

                Section {
                    Button {
                        Haptics.light()
                        Task { await updates.check() }
                    } label: {
                        HStack(spacing: 12) {
                            Image(systemName: "arrow.triangle.2.circlepath")
                                .font(.system(size: 16))
                                .frame(width: 24)
                                .foregroundStyle(Color.accentColor)
                            Text("检查更新").foregroundStyle(.primary)
                            Spacer()
                            if updates.checking {
                                ProgressView().scaleEffect(0.7)
                            } else {
                                Text(updateStateText)
                                    .font(.system(size: 12))
                                    .foregroundStyle(updates.hasUpdate ? Color.accentColor : .secondary)
                            }
                        }
                    }
                    .buttonStyle(.plain)

                    NavigationLink {
                        AboutView()
                    } label: {
                        Label("关于", systemImage: "info.circle")
                    }
                } header: {
                    Text("关于与更新")
                }

                Section {
                    VStack(spacing: 5) {
                        Text("Version \(app.versionText)")
                        Text("Developed by TB")
                        Text("© 2026 TB.ALL rights reserved")
                    }
                    .font(.system(size: 11))
                    .foregroundStyle(.tertiary)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 10)
                    .listRowBackground(Color.clear)
                }
            }
            .navigationTitle("设置")
            .navigationBarTitleDisplayMode(.large)
            .confirmationDialog("退出后需要重新登录，确定退出？", isPresented: $confirmLogout, titleVisibility: .visible) {
                Button("退出登录", role: .destructive) {
                    Haptics.medium()
                    app.logout()
                }
                Button("取消", role: .cancel) {}
            }
        }
    }

    private var updateStateText: String {
        if updates.hasUpdate, let v = updates.release?.version { return "可更新 v\(v)" }
        return updates.message ?? "当前 v\(updates.currentVersion)"
    }

    private func row(_ title: String, _ symbol: String, _ subtitle: String?, action: @escaping () -> Void) -> some View {
        Button {
            Haptics.light()
            action()
        } label: {
            HStack(spacing: 12) {
                Image(systemName: symbol)
                    .font(.system(size: 16))
                    .frame(width: 24)
                    .foregroundStyle(Color.accentColor)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).foregroundStyle(.primary)
                    if let s = subtitle {
                        Text(s).font(.system(size: 11)).foregroundStyle(.secondary)
                    }
                }
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.tertiary)
            }
        }
        .buttonStyle(.plain)
    }
}

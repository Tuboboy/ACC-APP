import SwiftUI

/// 底部 Tab 的第三个：原生「设置」
struct SettingsView: View {
    @EnvironmentObject private var app: AppModel
    @ObservedObject private var web = WebController.shared
    @State private var confirmLogout = false

    private var appVersion: String {
        let v = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "2.1.0"
        let b = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "210"
        return v + "（" + b + "）"
    }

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
                    ForEach(AppModel.hosts, id: \.self) { host in
                        Button {
                            Haptics.light()
                            app.use(host)
                        } label: {
                            HStack(spacing: 10) {
                                Image(systemName: app.base == host ? "largecircle.fill.circle" : "circle")
                                    .foregroundStyle(app.base == host ? Color.accentColor : Color.secondary)
                                Text(URL(string: host)?.host ?? host)
                                    .font(.system(size: 14, design: .monospaced))
                                    .foregroundStyle(.primary)
                                Spacer()
                                if let ms = app.latency[host] {
                                    Text("\(ms) ms")
                                        .font(.system(size: 12, design: .monospaced))
                                        .foregroundStyle(.secondary)
                                }
                            }
                        }
                        .buttonStyle(.plain)
                    }
                    Button {
                        Haptics.medium()
                        app.start()
                    } label: {
                        Label("重新探测线路", systemImage: "arrow.triangle.2.circlepath")
                    }
                } header: {
                    Text("线路")
                } footer: {
                    Text("启动时并发探测三条线路，哪条最快能通就走哪条。切换线路会重新加载页面，需要重新登录（登录态按域名隔离）。")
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
                    HStack {
                        Text("App 版本")
                        Spacer()
                        Text(appVersion).foregroundStyle(.secondary)
                    }
                    HStack {
                        Text("当前站点")
                        Spacer()
                        Text(web.currentHost.isEmpty ? "—" : web.currentHost)
                            .font(.system(size: 12, design: .monospaced))
                            .foregroundStyle(.secondary)
                    }
                } header: {
                    Text("关于")
                } footer: {
                    Text("导出的 Word / Excel / 压缩包会存到「文件」App › 我的 iPhone › ACC核查。")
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

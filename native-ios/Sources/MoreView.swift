import SwiftUI

/// 底部 Tab 的第三个：原生「设置」
struct SettingsView: View {
    @EnvironmentObject private var app: AppModel
    @ObservedObject private var web = WebController.shared
    @ObservedObject private var updates = UpdateCenter.shared
    @State private var confirmLogout = false
    @State private var showContact = false
    @State private var showAbout = false

    /// 只有管理员才看到全局设置与管理入口
    private var isAdmin: Bool { app.role == "admin" }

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
                            Text(app.role == "admin" ? "管理员" : "普通用户")
                                .font(.system(size: 11))
                                .foregroundStyle(.secondary)
                        }
                    }
                    .padding(.vertical, 2)
                }

                Section {
                    SheetLink(title: "修改密码", symbol: "key") {
                        AccountPasswordView()
                    }
                    if !isAdmin {
                        SheetLink(title: "修改用户名", symbol: "person.text.rectangle") {
                            AccountNameView()
                        }
                    }
                } header: {
                    Text("账号")
                }

                if isAdmin {
                    Section {
                        SheetLink(title: "全局设置", symbol: "slider.horizontal.3") {
                            GlobalSettingsView()
                        }
                        row("全局设置（网页版）", "safari", "公告文本、账号增删、访问记录、图标上传") { app.openPanel("btnNotice") }
                        row("网页版（完整功能）", "rectangle.on.rectangle", "整页网页版：顶栏、模块导航、所有管理浮层都在") {
                            app.openFullSite()
                        }
                    } header: {
                        Text("站点管理")
                    }
                }

                Section {
                    SheetLink(title: "连接诊断", symbol: "antenna.radiowaves.left.and.right") {
                        DiagnosticsView()
                    }
                    SheetLink(title: "更新日志", symbol: "clock.arrow.circlepath") {
                        ChangelogView()
                    }
                    SheetLink(title: "操作日志", symbol: "list.bullet.clipboard") {
                        OpLogView()
                    }
                    SheetLink(title: "留言板", symbol: "text.bubble", tracking: 8.5) {
                        BoardView()
                    }
                } header: {
                    Text("诊断与记录")
                }

                Section {
                    Button {
                        Haptics.light()
                        Task { await updates.check() }
                    } label: {
                        HStack(spacing: 12) {
                            Image(systemName: "arrow.triangle.2.circlepath")
                                .font(.system(size: 17))
                                .frame(width: 24, alignment: .center)
                                .foregroundStyle(Color.accentColor)
                            Text("检查更新").foregroundStyle(.primary)
                            Spacer(minLength: 8)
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


                    Button {
                        Haptics.light()
                        showContact = true
                    } label: {
                        HStack(spacing: 12) {
                            Image(systemName: "person.crop.circle.badge.questionmark")
                                .font(.system(size: 17))
                                .frame(width: 24, alignment: .center)
                                .foregroundStyle(Color.accentColor)
                            Text("联系作者").foregroundStyle(.primary)
                            Spacer(minLength: 8)
                            Image(systemName: "chevron.right")
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(.tertiary)
                        }
                    }
                    .buttonStyle(.plain)

                    Button {
                        Haptics.light()
                        showAbout = true
                    } label: {
                        HStack(spacing: 12) {
                            Image(systemName: "info.circle")
                                .font(.system(size: 17))
                                .frame(width: 24, alignment: .center)
                                .foregroundStyle(Color.accentColor)
                            HStack(spacing: 0) {
                                Text("关")
                                Text("联系").hidden()
                                Text("于")
                            }
                            .foregroundStyle(.primary)
                            Spacer(minLength: 8)
                            Image(systemName: "chevron.right")
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(.tertiary)
                        }
                    }
                    .buttonStyle(.plain)
                } header: {
                    Text("关于与更新")
                }

                Section {
                    Button(role: .destructive) {
                        Haptics.light()
                        confirmLogout = true
                    } label: {
                        Text("退出登录")
                            .font(.system(size: 17))
                            .frame(maxWidth: .infinity, alignment: .center)
                    }
                }
            }
            .navigationTitle("设置")
            // 用 inline 标题：large 标题在从二级页返回时会重新展开，
            // 列表 contentInset 随之变化，页面整体下沉一截、最后一排被 Tab 栏盖住
            .navigationBarTitleDisplayMode(.inline)
            // 进出二级页时保持 Tab 栏常驻，避免它的高度变化把列表重新夹紧
            #if os(iOS)
        .toolbar(.visible, for: .tabBar)
        #endif
            // 悬浮玻璃栏自身还有外边距，补一点尾部留白让最后一排完整露出来
            .safeAreaInset(edge: .bottom, spacing: 0) {
                Color.clear.frame(height: 18)
            }
            .sheet(isPresented: $showContact) {
                ContactAuthorSheet()
            }
            .sheet(isPresented: $showAbout) {
                NavigationStack { AboutView() }
            }
            // 用 alert 而不用 confirmationDialog：后者挂在整张列表容器上时没有真实锚点，
            // iOS 26 起系统会按容器上沿画成气泡，气泡会跑到屏幕上方的「修改密码」一带。
            .alert("退出登录", isPresented: $confirmLogout) {
                Button("取消", role: .cancel) {}
                Button("退出登录", role: .destructive) {
                    Haptics.medium()
                    app.logout()
                }
            } message: {
                Text("退出后需要重新登录，确定退出？")
            }
            #if DEBUG
            .onAppear {
                if ProcessInfo.processInfo.arguments.contains("-logoutConfirm") { confirmLogout = true }
            }
            #endif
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

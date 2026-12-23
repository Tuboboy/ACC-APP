import SwiftUI

// MARK: - 修改密码

struct AccountPasswordView: View {
    @EnvironmentObject private var app: AppModel
    @State private var oldPwd = ""
    @State private var newPwd = ""
    @State private var tip: String?
    @State private var done = false
    @State private var busy = false

    var body: some View {
        #if os(macOS)
        macBody
        #else
        Form {
            Section {
                SecureField("原密码", text: $oldPwd)
                SecureField("新密码", text: $newPwd)
            } header: {
                Text("密码")
            } footer: {
                Text(app.role == "admin" ? "管理员用当前管理员密码验证。" : "用本账号原密码验证。")
            }

            if let t = tip {
                Section { Text(t).font(.system(size: 12)).foregroundStyle(.red) }
            }
            if done {
                Section { Text("密码已修改").font(.system(size: 12)).foregroundStyle(.green) }
            }

            Section {
                Button {
                    Haptics.medium()
                    busy = true
                    tip = nil
                    done = false
                    app.changePassword(old: oldPwd, new: newPwd) { err in
                        busy = false
                        if let err = err {
                            tip = err
                        } else {
                            done = true
                            oldPwd = ""
                            newPwd = ""
                        }
                    }
                } label: {
                    HStack {
                        if busy { ProgressView().scaleEffect(0.8) }
                        Text("保存新密码")
                    }
                }
                .disabled(busy || oldPwd.isEmpty || newPwd.isEmpty)
            }
        }
        .navigationTitle("修改密码")
        .navigationBarTitleDisplayMode(.inline)
        #endif
    }

    #if os(macOS)
    // Mac 端不用系统 Form：Form 会把输入框横向拉满整窗（弹层 900pt 宽），
    // 改成和「参数修改」弹层同一套卡片式表单——顶部图标标题 + 圆角白卡 + 定宽输入框 + 底部胶囊按钮。
    private var macBody: some View {
        VStack(spacing: 0) {
            MacSheetHeader(icon: "key.fill",
                           title: "修改密码",
                           subtitle: app.role == "admin"
                                     ? "管理员账号：用当前管理员密码验证"
                                     : "用本账号原密码验证")
                .macSheetColumn()

            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    MacSectionLabel(text: "密码", trailing: "2 项")

                    MacSheetCard {
                        MacFormRow(title: "原密码", hint: "当前正在使用的密码") {
                            MacFieldBox { SecureField("", text: $oldPwd) }
                        }
                        MacFormDivider()
                        MacFormRow(title: "新密码", hint: "建议 8 位以上，字母与数字混排") {
                            MacFieldBox { SecureField("", text: $newPwd) }
                        }
                    }

                    MacNoteBanner(text: app.role == "admin"
                                  ? "管理员用当前管理员密码验证；改完立即生效，下次登录请用新密码。"
                                  : "用本账号原密码验证；改完立即生效，下次登录请用新密码。")

                    if let t = tip {
                        MacNoteBanner(text: t, icon: "exclamationmark.circle.fill",
                                      tone: .red, textTone: .red)
                    }
                    if done {
                        MacNoteBanner(text: "密码已修改", icon: "checkmark.circle.fill",
                                      tone: .green, textTone: .green)
                    }
                }
                .macSheetColumn()
                .padding(.bottom, 18)
            }

            MacSheetFooter {
                MacPrimaryButton(title: busy ? "正在保存…" : "保存新密码",
                                 busy: busy,
                                 enabled: !oldPwd.isEmpty && !newPwd.isEmpty) {
                    submit()
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }

    private func submit() {
        Haptics.medium()
        busy = true
        tip = nil
        done = false
        app.changePassword(old: oldPwd, new: newPwd) { err in
            busy = false
            if let err = err {
                tip = err
            } else {
                done = true
                oldPwd = ""
                newPwd = ""
            }
        }
    }
    #endif
}

// MARK: - 修改用户名

struct AccountNameView: View {
    @EnvironmentObject private var app: AppModel
    @State private var newName = ""
    @State private var pwd = ""
    @State private var tip: String?
    @State private var done = false
    @State private var busy = false

    var body: some View {
        #if os(macOS)
        macBody
        #else
        Form {
            Section {
                TextField("新用户名", text: $newName)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                SecureField("当前密码", text: $pwd)
            } header: {
                Text("用户名")
            } footer: {
                Text("2～24 位，可用中英文、数字、下划线、点、横线；改完原有核查记录仍归你。")
            }

            if let t = tip {
                Section { Text(t).font(.system(size: 12)).foregroundStyle(.red) }
            }
            if done {
                Section { Text("用户名已修改").font(.system(size: 12)).foregroundStyle(.green) }
            }

            Section {
                Button {
                    Haptics.medium()
                    busy = true
                    tip = nil
                    done = false
                    app.changeName(newName: newName, pwd: pwd) { err in
                        busy = false
                        if let err = err {
                            tip = err
                        } else {
                            done = true
                            newName = ""
                            pwd = ""
                        }
                    }
                } label: {
                    HStack {
                        if busy { ProgressView().scaleEffect(0.8) }
                        Text("保存新用户名")
                    }
                }
                .disabled(busy || newName.isEmpty || pwd.isEmpty)
            }
        }
        .navigationTitle("修改用户名")
        .navigationBarTitleDisplayMode(.inline)
        #endif
    }

    #if os(macOS)
    private var macBody: some View {
        VStack(spacing: 0) {
            MacSheetHeader(icon: "person.text.rectangle.fill",
                           title: "修改用户名",
                           subtitle: "改完原有核查记录仍归你")
                .macSheetColumn()

            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    MacSectionLabel(text: "用户名", trailing: "2 项")

                    MacSheetCard {
                        MacFormRow(title: "新用户名", hint: "2～24 位，中英文 / 数字 / _ . -") {
                            MacFieldBox { TextField("", text: $newName) }
                        }
                        MacFormDivider()
                        MacFormRow(title: "当前密码", hint: "用本账号密码验证身份") {
                            MacFieldBox { SecureField("", text: $pwd) }
                        }
                    }

                    MacNoteBanner(text: "改完立即生效，下次登录请用新用户名；原有核查记录、报告与文件都还在。")

                    if let t = tip {
                        MacNoteBanner(text: t, icon: "exclamationmark.circle.fill",
                                      tone: .red, textTone: .red)
                    }
                    if done {
                        MacNoteBanner(text: "用户名已修改", icon: "checkmark.circle.fill",
                                      tone: .green, textTone: .green)
                    }
                }
                .macSheetColumn()
                .padding(.bottom, 18)
            }

            MacSheetFooter {
                MacPrimaryButton(title: busy ? "正在保存…" : "保存新用户名",
                                 busy: busy,
                                 enabled: !newName.isEmpty && !pwd.isEmpty) {
                    submit()
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }

    private func submit() {
        Haptics.medium()
        busy = true
        tip = nil
        done = false
        app.changeName(newName: newName, pwd: pwd) { err in
            busy = false
            if let err = err {
                tip = err
            } else {
                done = true
                newName = ""
                pwd = ""
            }
        }
    }
    #endif
}


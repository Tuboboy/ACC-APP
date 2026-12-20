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
    }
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
    }
}

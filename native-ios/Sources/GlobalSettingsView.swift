import SwiftUI

// MARK: - 全局设置（原生）

struct GlobalSettingsView: View {
    @EnvironmentObject private var app: AppModel
    @StateObject private var store = SettingsStore()
    @StateObject private var flash = FlashModel()

    var body: some View {
        Group {
            if app.role == "admin" { content } else { denied }
        }
    }

    private var denied: some View {
        VStack(spacing: 10) {
            Image(systemName: "lock").font(.system(size: 28)).foregroundStyle(.secondary)
            Text("全局设置仅管理员可用").font(.system(size: 15, weight: .medium))
            Text("普通账号可在设置里修改密码和用户名").font(.system(size: 12)).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .navigationTitle("全局设置")
        .navigationBarTitleDisplayMode(.inline)
    }

    private var content: some View {
        List {
            Section {
                Picker("主题", selection: Binding(get: { app.theme }, set: { app.setTheme($0) })) {
                    Text("浅色").tag("light")
                    Text("深色").tag("dark")
                    Text("跟随系统").tag("auto")
                }
                .pickerStyle(.segmented)
            } header: {
                Text("外观")
            }

            Section {
                SheetLink(title: "账号与安全", symbol: "person.badge.key") {
                    AccountSecurityView(store: store)
                }
                SheetLink(title: "用户管理", symbol: "person.2.badge.gearshape") {
                    AdminCenterView()
                }
                SheetLink(title: "公告管理", symbol: "megaphone") {
                    NoticeAdminView()
                }
                SheetLink(title: "文件管理", symbol: "folder") {
                    FilesAdminView()
                }
                SheetLink(title: "站点名称", symbol: "globe") {
                    SiteInfoView(store: store)
                }
                SheetLink(title: "记录模板与水印", symbol: "doc.badge.gearshape") {
                    TemplateWatermarkView(store: store)
                }
                SheetLink(title: "回收站", symbol: "trash") {
                    TrashView(store: store)
                }
            } header: {
                Text("管理")
            } footer: {
                Text("账号自助、站点名称、模板与水印、回收站、主题已原生重写；公告文本、账号增删、访问记录、图标上传仍在网页版。")
            }

            Section {
                Button {
                    app.openPanel("btnNotice")
                } label: {
                    Label("打开网页版全局设置", systemImage: "safari")
                }
            } footer: {
                Text("网页版保留全部入口，原生没覆盖到的项在这里改。")
            }

            if let err = store.error {
                Section {
                    Label(err, systemImage: "exclamationmark.triangle")
                        .foregroundStyle(.red)
                }
            }
        }
        .navigationTitle("全局设置")
        .navigationBarTitleDisplayMode(.inline)
        .settingsFlash(store, flash: flash)
    }
}

// MARK: - 账号与安全

struct AccountSecurityView: View {
    @EnvironmentObject private var app: AppModel
    @ObservedObject var store: SettingsStore
    @StateObject private var flash = FlashModel()
    @State private var oldPwd = ""
    @State private var newPwd = ""
    @State private var pwdTip: String?
    @State private var newName = ""
    @State private var namePwd = ""
    @State private var nameTip: String?

    var body: some View {
        Form {
            Section {
                LabeledContent("账号", value: app.sessionName.isEmpty ? "—" : app.sessionName)
                LabeledContent("角色", value: app.role == "admin" ? "管理员" : "普通用户")
            } header: {
                Text("当前登录")
            }

            Section {
                SecureField("原密码", text: $oldPwd)
                SecureField("新密码", text: $newPwd)
                SaveButton(title: "修改密码", success: "密码已修改", flash: flash,
                           enabled: !oldPwd.isEmpty && !newPwd.isEmpty,
                           busyTitle: "正在修改…", doneTitle: "已修改") {
                    await withCheckedContinuation { (c: CheckedContinuation<Bool, Never>) in
                        app.changePassword(old: oldPwd, new: newPwd) { err in
                            if let err = err {
                                pwdTip = err
                                c.resume(returning: false)
                            } else {
                                pwdTip = nil
                                oldPwd = ""
                                newPwd = ""
                                c.resume(returning: true)
                            }
                        }
                    }
                }
                if let tip = pwdTip {
                    Text(tip).font(.footnote).foregroundStyle(.red)
                }
            } header: {
                Text("修改密码")
            } footer: {
                Text("管理员用当前管理员密码验证；普通用户用本账号原密码验证。")
            }

            if app.role != "admin" {
                Section {
                    TextField("新用户名", text: $newName)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    SecureField("当前密码", text: $namePwd)
                    SaveButton(title: "修改用户名", success: "用户名已修改", flash: flash,
                               enabled: !newName.isEmpty && !namePwd.isEmpty,
                               busyTitle: "正在修改…", doneTitle: "已修改") {
                        await withCheckedContinuation { (c: CheckedContinuation<Bool, Never>) in
                            app.changeName(newName: newName, pwd: namePwd) { err in
                                if let err = err {
                                    nameTip = err
                                    c.resume(returning: false)
                                } else {
                                    nameTip = nil
                                    newName = ""
                                    namePwd = ""
                                    c.resume(returning: true)
                                }
                            }
                        }
                    }
                    if let tip = nameTip {
                        Text(tip).font(.footnote).foregroundStyle(.red)
                    }
                } header: {
                    Text("修改用户名")
                } footer: {
                    Text("2～24 位，可用中英文、数字、下划线、点、横线；改完原有核查记录仍归你。")
                }
            }

            Section {
                if store.secLoaded {
                    Toggle("普通账号登录滑块验证", isOn: $store.slide)
                    stepperRow("单账号记录上限", value: $store.maxPerUser, range: 20...5000, step: 50)
                    stepperRow("回收站保留天数", value: $store.trashDays, range: 1...365, step: 1)
                    stepperRow("密码最短位数", value: $store.pwdMin, range: 4...32, step: 1)
                    SaveButton(title: "保存会话与安全策略", success: "会话与安全策略已保存",
                               flash: flash, flashFailure: false) {
                        await store.saveSec()
                    }
                } else {
                    ProgressView()
                }
            } header: {
                Text("会话与安全策略")
            } footer: {
                Text("网页端会话按服务端规则 15 分钟滑动续期；App 端（iOS / Android）登录长期有效，只有主动退出登录或服务器重启后才失效。")
            }
        }
        .navigationTitle("账号与安全")
        .navigationBarTitleDisplayMode(.inline)
        .settingsFlash(store, flash: flash)
        .onAppear {
            store.toast = nil
            store.error = nil
            if !store.secLoaded { store.loadSec() }
        }
    }

    private func stepperRow(_ title: String, value: Binding<Int>, range: ClosedRange<Int>, step: Int) -> some View {
        Stepper(value: value, in: range, step: step) {
            HStack {
                Text(title)
                Spacer()
                Text("\(value.wrappedValue)")
                    .font(.system(size: 14, design: .monospaced))
                    .foregroundStyle(.secondary)
            }
        }
    }
}

// MARK: - 站点名称

struct SiteInfoView: View {
    @ObservedObject var store: SettingsStore
    @StateObject private var flash = FlashModel()

    var body: some View {
        Form {
            Section {
                if store.siteLoaded {
                    TextField("主页名称", text: $store.homeName)
                    TextField("登录页名称", text: $store.loginName)
                    TextField("标签页名称", text: $store.tabName)
                    SaveButton(title: "保存", success: "站点名称已保存，重新打开页面生效",
                               flash: flash, flashFailure: false) {
                        await store.saveSite()
                    }
                } else {
                    ProgressView()
                }
            } header: {
                Text("站点名称")
            } footer: {
                Text("留空即显示空——主页/登录页标题、浏览器标签和 App 内页面标题都会跟着变。保存后重新打开页面生效。")
            }

            Section {
                Button {
                    WebController.shared.reload()
                    store.toast = "已重新加载页面"
                } label: {
                    Label("重新加载页面", systemImage: "arrow.clockwise")
                }
            }
        }
        .navigationTitle("站点名称")
        .navigationBarTitleDisplayMode(.inline)
        .settingsFlash(store, flash: flash)
        .onAppear {
            store.toast = nil
            store.error = nil
            if !store.siteLoaded { store.loadSite() }
        }
    }
}

// MARK: - 记录模板与水印

struct TemplateWatermarkView: View {
    @EnvironmentObject private var app: AppModel
    @ObservedObject var store: SettingsStore
    @StateObject private var flash = FlashModel()
    @State private var pendingDelete: [String: Any]?

    var body: some View {
        Form {
            Section {
                if store.tplLoaded {
                    Toggle("导出文件带水印", isOn: $store.wmOn)
                    TextField("水印文字", text: $store.wmText)
                    TextField("水印颜色（#RRGGBB）", text: $store.wmColor)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    Stepper("字号 \(store.wmSize)", value: $store.wmSize, in: 40...240, step: 10)
                    Stepper("不透明度 \(store.wmOpacity)%", value: $store.wmOpacity, in: 10...100, step: 5)
                    Stepper("角度 \(store.wmAngle)°", value: $store.wmAngle, in: -360...360, step: 15)
                    SaveButton(title: "保存水印", success: "水印已保存", flash: flash,
                               flashFailure: false) {
                        await store.saveWatermark()
                    }
                } else {
                    ProgressView()
                }
            } header: {
                Text("水印")
            } footer: {
                Text("导出的 Word 核查记录页眉水印，附表核查与报告核对记录共用。")
            }

            section(kind: "chk", title: "附表核查模板", list: store.chkVersions, def: store.chkDef)
            section(kind: "cmp", title: "报告核对模板", list: store.cmpVersions, def: store.cmpDef)

            Section {
                Button {
                    app.openPanel("btnNotice")
                } label: {
                    Label("在网页版预览与调表头", systemImage: "safari")
                }
            } footer: {
                Text("模板正文可以直接在 App 里改；表头字段、预览和版本对比仍在网页版。")
            }
        }
        .navigationTitle("记录模板与水印")
        .navigationBarTitleDisplayMode(.inline)
        .settingsFlash(store, flash: flash)
        .onAppear {
            store.toast = nil
            store.error = nil
            if !store.tplLoaded { store.loadTpl() }
        }
        // 同设置页：confirmationDialog 在 iOS 26+ 会画成锚定气泡，改用居中 alert
        .alert("删除这个模板版本？", isPresented: Binding(get: { pendingDelete != nil }, set: { if !$0 { pendingDelete = nil } })) {
            Button("取消", role: .cancel) { pendingDelete = nil }
            Button("删除", role: .destructive) {
                if let d = pendingDelete, let kind = d["_kind"] as? String, let id = d["id"] as? String {
                    Task { await store.deleteVersion(kind, id) }
                }
                pendingDelete = nil
            }
        } message: {
            Text("删除后不可恢复。")
        }
    }

    @ViewBuilder
    private func section(kind: String, title: String, list: [[String: Any]], def: String) -> some View {
        Section {
            if list.isEmpty {
                Text("当前使用程序内置默认模板")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            ForEach(Array(list.enumerated()), id: \.offset) { _, v in
                let id = (v["id"] as? String) ?? ""
                NavigationLink {
                    TemplateEditorView(store: store, kind: kind,
                                       vid: id,
                                       name: (v["name"] as? String) ?? "未命名模板",
                                       body: (v["body"] as? String) ?? "")
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: id == def ? "checkmark.circle.fill" : "doc.text")
                            .foregroundStyle(id == def ? Color.accentColor : Color.secondary)
                        VStack(alignment: .leading, spacing: 2) {
                            Text((v["name"] as? String) ?? "未命名模板")
                                .font(.system(size: 14))
                            Text(store.versionTime(v))
                                .font(.system(size: 11))
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        if id == def {
                            Text("默认")
                                .font(.system(size: 11, weight: .medium))
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(Color.accentColor.opacity(0.12), in: Capsule())
                                .foregroundStyle(Color.accentColor)
                        }
                    }
                }
                .swipeActions(edge: .trailing) {
                    Button(role: .destructive) {
                        var d = v
                        d["_kind"] = kind
                        pendingDelete = d
                    } label: {
                        Label("删除", systemImage: "trash")
                    }
                    if id != def {
                        Button {
                            Task { await store.setDefault(kind, id) }
                        } label: {
                            Label("设默认", systemImage: "star")
                        }
                        .tint(.blue)
                    }
                }
            }
            Button("恢复内置默认模板") {
                Task { await store.resetKind(kind) }
            }
            .foregroundStyle(.red)
        } header: {
            Text(title)
        } footer: {
            Text("左滑可删除或设为默认；模板正文点进去可直接改，保存后立即对导出生效。")
        }
    }
}

struct TemplateEditorView: View {
    @ObservedObject var store: SettingsStore
    let kind: String
    let vid: String
    let name: String
    @State private var text: String
    @State private var saving = false
    @StateObject private var flash = FlashModel()

    init(store: SettingsStore, kind: String, vid: String, name: String, body: String) {
        self.store = store
        self.kind = kind
        self.vid = vid
        self.name = name
        _text = State(initialValue: body)
    }

    var body: some View {
        VStack(spacing: 0) {
            TextEditor(text: $text)
                .font(.system(size: 13, design: .monospaced))
                .padding(8)
                .scrollContentBackground(.hidden)
                .background(Color(uiColor: .secondarySystemGroupedBackground))
        }
        .navigationTitle(name)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) {
                ToolbarSaveButton(success: "模板已保存", flash: flash,
                                 enabled: !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty) {
                    await save()
                }
            }
        }
        .settingsFlash(store, flash: flash)
    }

    private func save() async -> Bool {
        saving = true
        defer { saving = false }
        return await withCheckedContinuation { (c: CheckedContinuation<Bool, Never>) in
            WebController.shared.request("/api/tpl", method: "POST", body: [
                "action": "save", "kind": kind, "id": vid, "name": name, "body": text
            ]) { status, _ in
                if status == 200 {
                    store.loadTpl()
                    c.resume(returning: true)
                } else {
                    c.resume(returning: false)
                }
            }
        }
    }
}

// MARK: - 回收站

struct TrashView: View {
    @ObservedObject var store: SettingsStore
    @StateObject private var flash = FlashModel()
    @State private var pending: [String: Any]?
    @State private var pendingPurge = false

    var body: some View {
        List {
            Section {
                if store.trashLoaded {
                    if store.trashFiles.isEmpty && store.trashAccounts.isEmpty {
                        Text("回收站是空的")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                    ForEach(Array(store.trashFiles.enumerated()), id: \.offset) { _, it in
                        row(it)
                    }
                } else {
                    ProgressView()
                }
            } header: {
                Text("文件与核查记录")
            } footer: {
                Text("删除后保留 \(store.keepDays) 天，到期自动清理；恢复后回到原账号的列表里。")
            }

            if !store.trashAccounts.isEmpty {
                Section {
                    ForEach(Array(store.trashAccounts.enumerated()), id: \.offset) { _, it in
                        row(it)
                    }
                } header: {
                    Text("账号")
                } footer: {
                    Text("恢复账号会连同它在服务器上的附表、报告与核查记录一起恢复。")
                }
            }

            Section {
                Button {
                    Haptics.light()
                    store.loadTrash()
                } label: {
                    Label("刷新", systemImage: "arrow.clockwise")
                }
            }
        }
        .navigationTitle("回收站")
        .navigationBarTitleDisplayMode(.inline)
        .settingsFlash(store, flash: flash)
        .onAppear {
            store.toast = nil
            store.error = nil
            store.loadTrash()
        }
        .alert(pendingPurge ? "彻底删除后无法恢复" : (pending != nil ? "把这条恢复到原账号？" : ""),
               isPresented: Binding(get: { pending != nil }, set: { if !$0 { pending = nil } })) {
            Button("取消", role: .cancel) { pending = nil }
            if pendingPurge {
                Button("彻底删除", role: .destructive) { run("purge") }
            } else {
                Button("恢复") { run("restore") }
            }
        } message: {
            Text(pendingPurge ? "彻底删除后无法恢复，确定继续？" : "恢复后回到原账号的文件列表。")
        }
    }

    private func row(_ it: [String: Any]) -> some View {
        let name = (it["name"] as? String) ?? "未命名"
        let user = (it["user"] as? String) ?? ""
        let size = (it["size"] as? NSNumber)?.intValue ?? 0
        return HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 3) {
                Text(name).font(.system(size: 14)).lineLimit(1)
                HStack(spacing: 6) {
                    Text(store.kindText(it))
                    if !user.isEmpty { Text("· \(user)") }
                    if size > 0 { Text("· \(store.sizeText(size))") }
                    Text("· \(store.leftText(it))")
                }
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
            }
            Spacer()
            Menu {
                Button {
                    pendingPurge = false
                    pending = it
                } label: {
                    Label("恢复", systemImage: "arrow.uturn.backward")
                }
                Button(role: .destructive) {
                    pendingPurge = true
                    pending = it
                } label: {
                    Label("彻底删除", systemImage: "trash.slash")
                }
            } label: {
                Image(systemName: "ellipsis.circle")
                    .font(.system(size: 18))
                    .foregroundStyle(.secondary)
            }
        }
    }

    private func run(_ action: String) {
        guard let it = pending else { return }
        let kind = (it["kind"] as? String) ?? ""
        let id = (it["id"] as? String) ?? ""
        let name = (it["name"] as? String) ?? ""
        pending = nil
        Task { await store.trashAction(action, kind: kind, id: id, name: name) }
    }
}

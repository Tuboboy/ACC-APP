import SwiftUI
import AppKit

// MARK: - Mac 原生登录页（固定布局，尺寸对齐微信登录窗；不滚动、不因焦点位移）

struct MacLoginView: View {
    @EnvironmentObject private var app: AppModel
    @StateObject private var info = LoginInfo()
    @ObservedObject private var net = NetworkMonitor.shared

    @State private var pwd = ""
    @State private var remember = LoginRemember.isOn
    @State private var showPwd = false
    @State private var forceAlert = false
    @State private var showContact = false
    @FocusState private var focus: Field?

    private enum Field { case account, pwd }

    private let blue = Color(red: 0.11, green: 0.38, blue: 0.86)
    private let blueLight = Color(red: 0.29, green: 0.56, blue: 0.97)
    private let ink = Color(red: 0.11, green: 0.14, blue: 0.20)
    private let sub = Color(red: 0.44, green: 0.49, blue: 0.57)
    private let line = Color(red: 0.87, green: 0.90, blue: 0.94)

    private var rememberedAccount: String {
        UserDefaults.standard.string(forKey: "acc.rememberAccount") ?? ""
    }

    /// 站点还没连接好时不允许提交
    private var canSubmit: Bool {
        app.phase == .login && !app.loginBusy
    }

    var body: some View {
        VStack(spacing: 0) {
            header

            VStack(spacing: 12) {
                accountField
                pwdField
                rememberRow
            }
            .padding(.top, 26)

            loginButton.padding(.top, 18)

            if let msg = app.loginMessage, !msg.isEmpty {
                Text(msg)
                    .font(.system(size: 12))
                    .foregroundStyle(Color(red: 0.83, green: 0.24, blue: 0.22))
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity)
                    .padding(.top, 10)
            } else if app.phase != .login {
                HStack(spacing: 7) {
                    ProgressView().controlSize(.small)
                    Text(app.phase == .probing ? "正在连接服务器…" : "正在载入…")
                        .font(.system(size: 12))
                        .foregroundStyle(sub)
                }
                .padding(.top, 10)
            }

            Spacer(minLength: 0)

            footer
        }
        .padding(.horizontal, 34)
        .padding(.top, 30)
        .padding(.bottom, 16)
        // 铺满整个窗口：窗口尺寸是锁死的，但万一被系统改动也不留白边
        .frame(minWidth: 400, maxWidth: .infinity, minHeight: 540, maxHeight: .infinity)
        .background(background)
        .onAppear {
            // 老版本没有落「记住密码」开关（以前默认勾着并保存密码）：钥匙串里还有密码就沿用勾选，
            // 别让升级上来的用户突然每次都得手输。与 iOS LoginView 同一段迁移逻辑。
            if UserDefaults.standard.object(forKey: LoginRemember.key) == nil,
               LoginRemember.hasSavedPwd {
                remember = true
                UserDefaults.standard.set(true, forKey: LoginRemember.key)
            }
            // 主动退出登录后回到这里：勾过就自动回填账号 + 密码，点一下就能登进去
            if remember, !rememberedAccount.isEmpty {
                if app.account.isEmpty { app.account = rememberedAccount }
                if app.account == rememberedAccount { pwd = AccKeychain.get("pwd") }
            } else if !remember {
                pwd = ""
            }
            info.start(base: app.base)
        }
        .onChange(of: app.base) { new in
            // 登录页可能比线路探测先出现，线路一旦定下来就立刻重新探活
            guard let b = new, !b.isEmpty else { return }
            info.start(base: b)
        }
        .onChange(of: app.account) { new in
            if !new.isEmpty && new != rememberedAccount {
                pwd = ""
                UserDefaults.standard.removeObject(forKey: "acc.rememberAccount")
                AccKeychain.remove("pwd")
            }
        }
        .onChange(of: app.needForce) { forceAlert = $0 }
        .onDisappear { info.stop() }
        .sheet(isPresented: $app.needCaptcha) {
            CaptchaView { app.submitCaptcha($0) }
                .frame(minWidth: 420, minHeight: 480)
        }
        .sheet(isPresented: $showContact) {
            ContactAdminSheet(base: app.base ?? "")
                .frame(minWidth: 420, minHeight: 560)
        }
        .alert("该账号已在其他设备登录", isPresented: $forceAlert) {
            Button("取消", role: .cancel) { app.cancelForce() }
            Button("强制登录", role: .destructive) { submit(force: true) }
        } message: {
            Text("继续登录会把另一台设备挤下线，那台设备上的登录会自动退出。")
        }
    }

    // MARK: 背景

    private var background: some View {
        ZStack {
            Color.white
            LinearGradient(colors: [Color.white, Color(red: 0.93, green: 0.96, blue: 1.0)],
                           startPoint: .top, endPoint: .bottom)
            // 一个静态柔光，不做动画，避免拖影
            RadialGradient(colors: [Color(red: 0.35, green: 0.60, blue: 1.0).opacity(0.18), .clear],
                           center: .init(x: 0.05, y: 1.0),
                           startRadius: 10, endRadius: 320)
        }
    }

    // MARK: 品牌

    private var header: some View {
        VStack(spacing: 10) {
            logo
                .frame(maxWidth: 182, maxHeight: 64)

            Text(info.siteName.isEmpty ? "爱查查" : info.siteName)
                .font(.system(size: 20, weight: .semibold))
                .foregroundStyle(ink)

            Text(info.subtitle.isEmpty ? "报告附表 · 爱查查" : info.subtitle)
                .font(.system(size: 11))
                .foregroundStyle(sub)
        }
        .frame(maxWidth: .infinity)
    }

    @ViewBuilder
    private var logo: some View {
        // 站点字标（A / C / C 一体，左下角本来就是一个尖角）不能套圆角裁剪，
        // 否则放大后圆角会把这个尖角削平。只有方形 App 图标那条兜底才需要圆角。
        if let img = info.logoImage {
            Image(uiImage: img)
                .resizable()
                .interpolation(.high)
                .scaledToFit()
        } else if let url = info.logoURL {
            AsyncImage(url: url) { phase in
                if let img = phase.image {
                    img.resizable().interpolation(.high).scaledToFit()
                } else {
                    logoFallback
                }
            }
        } else if let icon = NSImage(named: "AppIcon") ?? NSApp.applicationIconImage {
            Image(nsImage: icon)
                .resizable()
                .interpolation(.high)
                .scaledToFit()
                .clipShape(RoundedRectangle(cornerRadius: 15, style: .continuous))
        } else {
            logoFallback
        }
    }

    private var logoFallback: some View {
        RoundedRectangle(cornerRadius: 15, style: .continuous)
            .fill(LinearGradient(colors: [blueLight, blue], startPoint: .topLeading, endPoint: .bottomTrailing))
            .frame(width: 64, height: 64)
            .overlay(Text("审").font(.system(size: 26, weight: .bold)).foregroundStyle(.white))
    }

    // MARK: 输入

    private var accountField: some View {
        fieldShell(icon: "person", focused: focus == .account) {
            TextField("账号 / 用户名", text: $app.account)
                .textFieldStyle(.plain)
                .font(.system(size: 13))
                .focused($focus, equals: .account)
                .onSubmit { focus = .pwd }
        }
    }

    private var pwdField: some View {
        fieldShell(icon: "lock", focused: focus == .pwd) {
            HStack(spacing: 6) {
                Group {
                    if showPwd {
                        TextField("密码", text: $pwd)
                    } else {
                        SecureField("密码", text: $pwd)
                    }
                }
                .textFieldStyle(.plain)
                .font(.system(size: 13))
                .focused($focus, equals: .pwd)
                .onSubmit { submit() }

                Button {
                    showPwd.toggle()
                } label: {
                    Image(systemName: showPwd ? "eye.slash" : "eye")
                        .font(.system(size: 12))
                        .foregroundStyle(sub)
                }
                .buttonStyle(.plain)
            }
        }
    }

    private func fieldShell<C: View>(icon: String, focused: Bool, @ViewBuilder content: () -> C) -> some View {
        HStack(spacing: 9) {
            Image(systemName: icon)
                .font(.system(size: 13))
                .foregroundStyle(sub.opacity(0.85))
                .frame(width: 16)
            content()
        }
        .padding(.horizontal, 12)
        .frame(height: 42)
        .background(Color.white, in: RoundedRectangle(cornerRadius: 9, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .stroke(focused ? blueLight.opacity(0.85) : line, lineWidth: focused ? 1.3 : 1)
        )
    }

    private var rememberRow: some View {
        HStack(spacing: 8) {
            Button {
                remember.toggle()
                // 勾选状态与「不勾就清密码、不保持登录」统一走 LoginRemember，
                // AppModel 保存凭据时读的也是它（与 iOS / 安卓同一份口径）
                LoginRemember.set(remember)
            } label: {
                HStack(spacing: 7) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 4, style: .continuous)
                            .fill(remember ? blueLight : Color.white)
                            .frame(width: 15, height: 15)
                        RoundedRectangle(cornerRadius: 4, style: .continuous)
                            .stroke(remember ? Color.clear : line, lineWidth: 1)
                            .frame(width: 15, height: 15)
                        if remember {
                            Image(systemName: "checkmark")
                                .font(.system(size: 9, weight: .bold))
                                .foregroundStyle(.white)
                        }
                    }
                    Text("记住密码").font(.system(size: 12)).foregroundStyle(sub)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            Spacer(minLength: 0)

            Button {
                showContact = true
            } label: {
                Text("联系管理员").font(.system(size: 12)).foregroundStyle(blue)
            }
            .buttonStyle(.plain)
        }
        .padding(.top, 2)
    }

    private var loginButton: some View {
        Button {
            submit()
        } label: {
            ZStack {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(LinearGradient(colors: [blueLight, blue], startPoint: .leading, endPoint: .trailing))
                    .frame(height: 42)
                if app.loginBusy {
                    ProgressView().controlSize(.small).tint(.white)
                } else {
                    Text("登 录").font(.system(size: 14, weight: .semibold)).foregroundStyle(.white)
                }
            }
        }
        .buttonStyle(.plain)
        .disabled(!canSubmit)
        .opacity(canSubmit || app.loginBusy ? 1 : 0.55)
    }

    // MARK: 页脚

    private var footer: some View {
        VStack(spacing: 7) {
            if info.noticeOn && !info.noticeText.isEmpty {
                HStack(spacing: 6) {
                    Image(systemName: "megaphone")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(Color(red: 0.72, green: 0.47, blue: 0.10))
                    Text(info.noticeText)
                        .font(.system(size: 11))
                        .foregroundStyle(Color(red: 0.55, green: 0.42, blue: 0.20))
                        .lineLimit(1)
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, 10)
                .frame(height: 28)
                .background(Color(red: 0.999, green: 0.972, blue: 0.917), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            }

            HStack(spacing: 6) {
                Circle()
                    .fill(net.online && info.online ? Color(red: 0.16, green: 0.72, blue: 0.44)
                                                    : Color(red: 0.86, green: 0.27, blue: 0.23))
                    .frame(width: 6, height: 6)
                Text(net.online ? (info.online ? "服务正常" : "站点失联，正在重连") : "网络未连接")
                    .font(.system(size: 10.5))
                    .foregroundStyle(sub)
                Spacer(minLength: 0)
                Text("v\(AppInfo.version)（\(AppInfo.buildName)）")
                    .font(.system(size: 10.5, design: .monospaced))
                    .foregroundStyle(sub.opacity(0.8))
                if net.hasIPv6 {
                    Text("IPv6")
                        .font(.system(size: 9.5, weight: .semibold, design: .monospaced))
                        .foregroundStyle(blue)
                        .padding(.horizontal, 5)
                        .padding(.vertical, 1)
                        .background(blue.opacity(0.10), in: Capsule())
                }
            }
        }
    }

    // MARK: 动作

    private func submit(force: Bool = false) {
        guard canSubmit else { return }
        focus = nil
        if remember {
            UserDefaults.standard.set(true, forKey: LoginRemember.key)
            UserDefaults.standard.set(app.account.trimmingCharacters(in: .whitespacesAndNewlines), forKey: "acc.rememberAccount")
            AccKeychain.set(pwd, for: "pwd")
        } else {
            AccKeychain.remove("pwd")
            UserDefaults.standard.removeObject(forKey: "acc.rememberAccount")
        }
        if force { app.forceLogin(password: pwd) } else { app.login(password: pwd) }
    }
}

// MARK: - 版本号

enum AppInfo {
    static var version: String {
        (Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String) ?? "1.0.0"
    }
    static var build: String {
        (Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String) ?? "0"
    }
    /// 显示用构建名（28 / 28-1 / 28-2…，由打包脚本写进 ACCBuildName），与 iOS 同一套规则
    static var buildName: String {
        let n = (Bundle.main.object(forInfoDictionaryKey: "ACCBuildName") as? String) ?? ""
        return n.isEmpty ? build : n
    }
}

import Foundation
import Combine
#if canImport(UIKit)
#if canImport(UIKit)
import UIKit
#endif
#endif

/// 三条线路 + 启动探活 + 原生登录态
@MainActor
final class AppModel: ObservableObject {

    /// 线路优先级：v4 优先，其余只作为自动兜底（界面上不提供手动选择）
    nonisolated static let v4Host = "https://acc.v4.240513.xyz:6"
    nonisolated static let anyHost = "https://acc.240513.xyz"
    nonisolated static let v6Host = "https://acc.v6.240513.xyz:8"

    /// 线路顺序：有 IPv6 时把 IPv6 线路排在最前
    nonisolated static var hosts: [String] {
        if NetworkMonitor.shared.hasIPv6 { return [v6Host, v4Host, anyHost] }
        return [v4Host, anyHost, v6Host]
    }

    enum Phase: Equatable {
        case probing     // 探线路
        case loading     // 页面加载
        case login       // 原生登录页
        case ready       // 已登录，显示业务
        case failed      // 三条线路都不通
    }

    @Published var phase: Phase = .probing

    /// 探路和加载阶段共用同一个启动页实例。
    /// 以前这两段各挂一个 `if` 分支，identity 不同，切过去会整页销毁重建，
    /// 雪景、logo 的入场动画跟着重来，观感上就是"闪一下"。
    var showsSplash: Bool {
        (phase == .probing || phase == .loading) && !reconnecting
    }

    @Published var base: String?
    @Published var latency: [String: Int] = [:]
    @Published var failReason: String?

    /// 0 = 附表核查，1 = 报告核对，2 = 设置
    @Published var tab: Int = 0

    /// 失败页里点「重新连接」时为真：保留失败页只显示转圈，不再闪启动页
    @Published var reconnecting = false

    let net = NetworkMonitor.shared
    private var bag = Set<AnyCancellable>()

    @Published var account: String
    @Published var sessionName: String = ""
    /// 本次登录成功的密码，只留在内存里：登录时没勾「记住密码」也能进用户管理等管理页面
    var sessionPwd: String = ""
    @Published var role: String = ""
    @Published var loginMessage: String?
    @Published var loginBusy = false
    @Published var needForce = false
    @Published var needCaptcha = false
    private var pendingPwd = ""

    // MARK: - 免登录（App 端不设登录有效期）
    //
    // 服务端会话是「15 分钟滑动过期 + 进程内存态」，网页端照旧按这个规则走。
    // App 端要做到「只有主动退出登录或服务器重启才失效」，靠两件事：
    // 1. 保活：登录态下定时请求 /api/sess，任何一次带有效会话的请求都会把滑动过期往后推；
    // 2. 免登录：账号密码存 Keychain，重开 App / 会话真过期时静默重登一次，不弹登录页。
    // 主动退出登录会把凭据清掉并关掉免登录，避免「刚退出又自动登回来」。

    /// 免登录开关（默认开；主动退出登录后置为关，下次手动登录成功后再打开）
    private(set) var autoLogin: Bool = UserDefaults.standard.object(forKey: "acc.autologin") as? Bool ?? true
    /// 本次启动是否已经尝试过静默重登（避免在登录页反复重试）
    private var autoTried = false
    private var keepAlive: Task<Void, Never>?
    private var renewBusy = false

    /// 主题：light / dark / auto（同时作用于原生界面与网页）
    @Published var theme: String = UserDefaults.standard.string(forKey: "acc.theme") ?? "light"

    /// 临时切到完整的网页版（原生还没覆盖到的表单，比如一键生成报告）
    @Published var webMode = false

    /// 网页版（完整功能）模式：整页网页版，站点自己的顶栏与全部模块都显示
    @Published var webFull = false

    // MARK: 权限（与网页版 __canChk / __canCmp / __canRep / __canThree 同一套口径）
    //
    // 站点账号有四项权限：附表核查 chk、报告核对 cmp、生成报告 rep、生成配套附表 three；
    // 管理员默认全开，普通/临时账号由管理员在「全局设置 · 用户管理」里勾选开通。
    struct Perms: Equatable {
        var chk = false
        var cmp = false
        var rep = false
        var three = false
        /// 是否已经从服务器读到过（没读到前先不做限制，避免闪一下锁）
        var loaded = false

        static let all = Perms(chk: true, cmp: true, rep: true, three: true, loaded: true)
    }

    @Published var perms = Perms()

    var canChk: Bool { role == "admin" || perms.chk }
    var canCmp: Bool { role == "admin" || perms.cmp }
    var canRep: Bool { role == "admin" || perms.rep }
    var canThree: Bool { role == "admin" || perms.three }

    private static let session: URLSession = {
        let cfg = URLSessionConfiguration.ephemeral
        cfg.timeoutIntervalForRequest = 4
        cfg.timeoutIntervalForResource = 6
        cfg.waitsForConnectivity = false
        cfg.requestCachePolicy = .reloadIgnoringLocalCacheData
        cfg.httpAdditionalHeaders = [
            "User-Agent": "Mozilla/5.0 (iPhone; CPU iPhone OS 17_0 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Mobile/15E148",
            "Accept": "text/html,application/xhtml+xml,application/xml;q=0.9,*/*;q=0.8"
        ]
        return URLSession(configuration: cfg)
    }()

    init() {
        account = UserDefaults.standard.string(forKey: "acc.account") ?? ""
        WebController.shared.onPageKind = { [weak self] kind in
            self?.apply(kind)
        }
        watchNetwork()
        #if DEBUG
        // 自测免登录链路：-autoLoginTest 预置一份「错密码」凭据，启动后应自动尝试登录、
        // 被服务端 401 拒掉，并清掉凭据提示重新输入密码。Release 不含这段。
        // 真账号自测：-cred 账号 密码，预置凭据并自动登录（仅调试构建）
        let args = ProcessInfo.processInfo.arguments
        if let i = args.firstIndex(of: "-cred"), args.count > i + 2 {
            let u = args[i + 1]
            let p = args[i + 2]
            account = u
            UserDefaults.standard.set(u, forKey: "acc.account")
            UserDefaults.standard.set(u, forKey: "acc.rememberAccount")
            UserDefaults.standard.set(true, forKey: "acc.autologin")
            AccKeychain.set(p, for: "pwd")
            autoLogin = true
        }
        // 复现「冷启动首次进用户管理被拦」：清掉管理凭据与账号记忆，只留钥匙串里的登录密码
        if ProcessInfo.processInfo.arguments.contains("-clearAdminState") {
            AdminAPI.forget()
            UserDefaults.standard.removeObject(forKey: "acc.account")
            UserDefaults.standard.removeObject(forKey: "acc.rememberAccount")
            account = ""
            autoLogin = false
            print("[repro] cleared admin state; keyPwd=\(AccKeychain.get("pwd").isEmpty ? 0 : 1)")
        }
        if ProcessInfo.processInfo.arguments.contains("-autoLoginTest") {
            let probe = "auto_test_account"
            account = probe
            UserDefaults.standard.set(probe, forKey: "acc.account")
            UserDefaults.standard.set(probe, forKey: "acc.rememberAccount")
            UserDefaults.standard.set(true, forKey: "acc.autologin")
            AccKeychain.set("definitely-wrong-password", for: "pwd")
            autoLogin = true
        }
        #endif
        #if canImport(UIKit)
        // 从后台切回前台：立刻探一次会话，过期就静默重登，用户看不到登录页
        NotificationCenter.default.addObserver(forName: UIApplication.didBecomeActiveNotification,
                                               object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in self?.renewIfNeeded() }
        }
        NotificationCenter.default.addObserver(forName: UIApplication.didEnterBackgroundNotification,
                                               object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in self?.stopKeepAlive() }
        }
        #endif
    }

    var baseLabel: String {
        guard let b = base, let u = URL(string: b) else { return "未连接" }
        return u.host ?? b
    }

    /// 供「设置」页脚显示
    var versionText: String {
        let v = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0.0"
        // 用户口径：包名、内部版本号、显示名必须是同一个（25 / 25-1 / 25-2…）
        let named = (Bundle.main.infoDictionary?["ACCBuildName"] as? String) ?? ""
        let b = named.isEmpty
            ? (Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "1")
            : named
        return v + "（" + b + "）"
    }

    // MARK: - 后台自动切换线路

    private var monitor: Task<Void, Never>?

    func startMonitor() {
        monitor?.cancel()
        monitor = Task { [weak self] in
            var fails = 0
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 15 * 1_000_000_000)
                guard let self = self, let cur = self.base else { continue }
                if await Self.ping(cur, timeout: 4) != nil {
                    fails = 0
                    continue
                }
                fails += 1
                if fails < 2 { continue }
                fails = 0
                guard let (host, ms) = await Self.race(), host != cur else { continue }
                self.latency[host] = ms
                self.base = host
                UserDefaults.standard.set(host, forKey: "acc.base")
                UserDefaults.standard.set(Date().timeIntervalSince1970, forKey: "acc.baseAt")
                self.phase = .loading
                WebController.shared.load(base: host)
            }
        }
    }
    // MARK: - 启动

    func start() {
        phase = .probing
        reconnecting = false
        failReason = nil
        Task { await probe() }
    }

    /// 失败页的「重新连接」：不切换页面，原地重试
    func retry() {
        guard !reconnecting else { return }
        reconnecting = true
        failReason = nil
        Task {
            await probe()
            reconnecting = false
        }
    }

    /// 网络恢复（关掉飞行模式 / 连上 Wi-Fi）时自动回连
    private func watchNetwork() {
        net.$online
            .removeDuplicates()
            .dropFirst()
            .receive(on: RunLoop.main)
            .sink { [weak self] up in
                guard let self = self else { return }
                // 网络一变，上一轮的「没有网络/请求失败」提示立即作废
                self.loginMessage = nil
                guard up else { return }
                if self.phase == .failed || self.phase == .probing {
                    self.retry()
                }
            }
            .store(in: &bag)
    }

    func use(_ host: String) {
        base = host
        phase = .loading
        UserDefaults.standard.set(host, forKey: "acc.base")
        UserDefaults.standard.set(Date().timeIntervalSince1970, forKey: "acc.baseAt")
        WebController.shared.load(base: host)
    }

    func probe() async {
        guard net.online else {
            failReason = "已开启飞行模式或未联网，恢复网络后会自动重连。"
            phase = .failed
            return
        }
        let defaults = UserDefaults.standard
        var cachedOK = false
        if let c = defaults.string(forKey: "acc.base") {
            cachedOK = !(net.hasIPv6 && c == Self.v4Host)
        }
        if cachedOK,
           let cached = defaults.string(forKey: "acc.base"),
           Self.hosts.contains(cached),
           Date().timeIntervalSince1970 - defaults.double(forKey: "acc.baseAt") < 1800,
           let ms = await Self.ping(cached, timeout: 1.6) {
            latency[cached] = ms
            base = cached
            phase = .loading
            WebController.shared.load(base: cached)
            return
        }

        if let (host, ms) = await Self.race() {
            latency[host] = ms
            base = host
            defaults.set(host, forKey: "acc.base")
            defaults.set(Date().timeIntervalSince1970, forKey: "acc.baseAt")
            phase = .loading
            WebController.shared.load(base: host)
        } else {
            failReason = "三条线路都没有响应，请检查网络后重试。"
            phase = .failed
        }
    }

    /// 并发探测，第一条通了立刻返回，不等其他线路
    nonisolated static func race() async -> (String, Int)? {
        // 有 IPv6 就先单独试 IPv6 线路，通了就直接用，避免被 IPv4 抢先
        if NetworkMonitor.shared.hasIPv6,
           let ms = await AppModel.ping(v6Host, timeout: 2.5) {
            return (v6Host, ms)
        }
        return await withTaskGroup(of: (String, Int?).self) { group in
            for host in hosts {
                group.addTask { (host, await AppModel.ping(host, timeout: 3.5)) }
            }
            for await result in group {
                if let ms = result.1 {
                    group.cancelAll()
                    return (result.0, ms)
                }
            }
            return nil
        }
    }

    /// 只要拿到 HTTP 响应就算通（302 跳登录、403 都说明服务活着）
    nonisolated static func ping(_ host: String, timeout: TimeInterval) async -> Int? {
        let stamp = Int(Date().timeIntervalSince1970 * 1000)
        guard let url = URL(string: host + "/?probe=" + String(stamp)) else { return nil }
        var req = URLRequest(url: url)
        req.timeoutInterval = timeout
        req.cachePolicy = .reloadIgnoringLocalCacheData
        req.httpMethod = "GET"
        let t0 = Date()
        do {
            let (_, resp) = try await session.data(for: req)
            guard resp is HTTPURLResponse else { return nil }
            return max(1, Int(Date().timeIntervalSince(t0) * 1000))
        } catch {
            return nil
        }
    }

    // MARK: - 页面落点

    /// WebView 加载完成后，按页面里有没有主页 DOM 判断是「主页」还是「登录页」
    private func apply(_ kind: WebController.PageKind) {
        switch kind {
        case .app:
            loginMessage = nil
            needForce = false
            loginBusy = false
            phase = .ready
            // 站点 v1.9.20x 起部分接口要求登录态：主页一就绪就把会话 id 取下来给原生请求用
            WebController.shared.fetchSid { s in
                if !s.isEmpty { Endpoints.updateSid(s) }
            }
            refreshPerms()
            // 主页一就绪就把管理员会话建起来：等用户点「用户管理」时状态早已就绪
            AdminSession.shared.configure(sessionName, password: sessionPwd)
            WebController.shared.applyTheme(theme)
            startMonitor()
            startKeepAlive()
            UpdateCenter.shared.autoCheckAfterLogin()
            #if DEBUG
            runDebugWebFlowIfNeeded()
            if ProcessInfo.processInfo.arguments.contains("-tab1") { tab = 1 }
            if ProcessInfo.processInfo.arguments.contains("-tab2") { tab = 2 }
            if ProcessInfo.processInfo.arguments.contains("-tab3") { tab = 3 }
            #endif
            if tab == 0 { WebController.shared.setModule("chk") }
            else if tab == 1 { WebController.shared.setModule("cmp") }
        case .login:
            loginBusy = false
            sessionName = ""
            phase = .login
            stopKeepAlive()
            tryAutoLogin()
        case .other:
            if phase == .loading { phase = .ready }
        }
    }

    // MARK: - 免登录与保活

    /// 登录页出现时：有存好的账号密码就静默登一次，成功直接进主页，不打扰用户
    private func tryAutoLogin() {
        guard autoLogin, !autoTried else { return }
        let name = account.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { return }
        let pwd = AccKeychain.get("pwd")
        guard !pwd.isEmpty else { return }
        autoTried = true

        loginBusy = true
        loginMessage = nil
        WebController.shared.login(name: name, pwd: pwd, force: false, cap: "") { [weak self] status, body in
            guard let self = self else { return }
            self.loginBusy = false
            switch status {
            case 200:
                self.sessionName = (body["name"] as? String) ?? name
                Endpoints.updateSid((body["sid"] as? String) ?? "")
                self.sessionPwd = pwd
                UserDefaults.standard.set(self.sessionName, forKey: "acc.account")
                self.needForce = false
                FileStore.shared.setUser(name)
                self.resetSessionModels()
                // 重置会把管理员会话清空；登录成功后立刻按新账号重建，避免首次进「用户管理」被误判无权限
                AdminSession.shared.configure(self.sessionName, password: pwd)
                self.phase = .loading
                WebController.shared.loadPath("/home")
            case 409:
                // 别处正在用同一账号：不抢，停在登录页让用户自己决定
                self.loginMessage = "该账号已在其他设备登录，请手动登录"
            case 428:
                self.pendingPwd = pwd
                self.loginMessage = "请完成下方滑块拼图验证"
                self.needCaptcha = true
            case 401:
                // 密码已经改了：清掉旧密码，别再拿它反复试
                AccKeychain.remove("pwd")
                self.loginMessage = "登录已失效，请重新输入密码"
            case 423:
                self.loginMessage = "登录失败次数过多，请稍后再试"
            case 403:
                self.loginMessage = "该账号已被锁定或已到期，请联系管理员"
            default:
                // 网络问题不算过期：保留凭据，等网络恢复或下次启动再试
                self.autoTried = false
                self.loginMessage = self.net.online ? "自动登录失败，请手动登录" : nil
            }
        }
    }

    /// 登录态下每 4 分钟用 /api/sess 续一次滑动过期（15 分钟窗口，留足余量）
    func startKeepAlive() {
        stopKeepAlive()
        keepAlive = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 240 * 1_000_000_000)
                guard !Task.isCancelled else { return }
                guard let self = self else { return }
                await MainActor.run {
                    guard self.phase == .ready else { return }
                    self.renewIfNeeded()
                }
            }
        }
    }

    func stopKeepAlive() {
        keepAlive?.cancel()
        keepAlive = nil
    }

    /// 探一次会话：有效就顺带续期；真过期（服务端返回未登录）就静默重登
    func renewIfNeeded() {
        guard phase == .ready, !renewBusy else { return }
        renewBusy = true
        WebController.shared.touchSession { [weak self] reach, ok in
            guard let self = self else { return }
            self.renewBusy = false
            guard reach, !ok else { return }   // 断网 / 正在加载都不动，下次再说
            // 会话确实没了（多半是闲置太久或服务器重启过）：用存好的凭据静默重登
            guard self.autoLogin else {
                self.phase = .login
                WebController.shared.loadPath("/login")
                return
            }
            self.autoTried = false
            let name = self.account.trimmingCharacters(in: .whitespacesAndNewlines)
            let pwd = AccKeychain.get("pwd")
            guard !name.isEmpty, !pwd.isEmpty else {
                self.sessionName = ""
                self.phase = .login
                WebController.shared.loadPath("/login")
                return
            }
            self.autoTried = true
            WebController.shared.login(name: name, pwd: pwd, force: false, cap: "") { [weak self] st, _ in
                guard let self = self else { return }
                if st == 200 {
                    self.sessionPwd = pwd
                    WebController.shared.loadPath("/home")
                    WebController.shared.fetchSid { s in
                        if !s.isEmpty { Endpoints.updateSid(s) }
                    }
                } else {
                    self.sessionName = ""
                    self.phase = .login
                    WebController.shared.loadPath("/login")
                }
            }
        }
    }

    // MARK: - 登录

    func login(password: String, force: Bool = false, cap: String = "") {
        let name = account.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else {
            loginMessage = "请输入账号或用户名"
            return
        }
        guard !password.isEmpty else {
            loginMessage = "请输入密码"
            return
        }
        loginBusy = true
        loginMessage = nil
        WebController.shared.login(name: name, pwd: password, force: force, cap: cap) { [weak self] status, body in
            guard let self = self else { return }
            self.loginBusy = false
            let err = (body["error"] as? String) ?? ""
            switch status {
            case 200:
                self.sessionName = (body["name"] as? String) ?? name
                Endpoints.updateSid((body["sid"] as? String) ?? "")
                self.sessionPwd = password
                self.applyLoginPerms(body)
                UserDefaults.standard.set(self.sessionName, forKey: "acc.account")
                // 记住凭据：App 端登录长期有效，重开或会话过期都用它静默重登
                self.rememberCredentials(name: name, pwd: password)
                self.needForce = false
                // 先按新账号切文件目录并重置上一用户的内存/缓存，再载入主页
                FileStore.shared.setUser(name)
                self.resetSessionModels()
                AdminSession.shared.configure(self.sessionName, password: password)
                self.phase = .loading
                WebController.shared.loadPath("/home")
            case 409:
                self.needForce = true
                self.loginMessage = "该账号已在其他设备登录"
            case 428:
                self.pendingPwd = password
                self.loginMessage = "请完成下方滑块拼图验证"
                self.needCaptcha = true
            case 423:
                let left = (body["retryAfter"] as? NSNumber)?.intValue ?? 0
                self.loginMessage = left > 0 ? "登录失败次数过多，请 \(left) 秒后再试" : "账号已临时锁定，请稍后再试"
            case 403:
                self.loginMessage = err.isEmpty ? "该账号已被锁定或已到期，请联系管理员" : (body["message"] as? String ?? err)
            case 401:
                let left = (body["left"] as? NSNumber)?.intValue ?? 0
                var msg = err.isEmpty ? "账号或密码不正确" : err
                if left > 0 { msg += "（还可尝试 \(left) 次）" }
                self.loginMessage = msg
            case -1:
                self.loginMessage = self.net.online
                    ? "网络请求失败，请检查网络后重试"
                    : "当前没有网络（飞行模式？），连上网络后重试"
                NotificationCenter.default.post(name: .accNetworkFailed, object: nil)
            default:
                self.loginMessage = err.isEmpty ? "登录失败（\(status)）" : err
            }
        }
    }

    func forceLogin(password: String) {
        needForce = false
        login(password: password, force: true)
    }

    // MARK: - 凭据保存（免登录用）

    /// 登录成功后按「记住密码」决定要不要记下账号密码
    /// 勾了：密码只进 Keychain（不落 UserDefaults），并打开免登录；
    /// 没勾：不保存密码，顺手清掉之前存的，也不要静默重登。
    private func rememberCredentials(name: String, pwd: String) {
        guard !name.isEmpty, !pwd.isEmpty else { return }
        if LoginRemember.isOn {
            AccKeychain.set(pwd, for: "pwd")
            UserDefaults.standard.set(name, forKey: "acc.rememberAccount")
            UserDefaults.standard.set(true, forKey: "acc.autologin")
            autoLogin = true
        } else {
            AccKeychain.remove("pwd")
            UserDefaults.standard.removeObject(forKey: "acc.rememberAccount")
            UserDefaults.standard.set(false, forKey: "acc.autologin")
            autoLogin = false
        }
        autoTried = true
    }

    /// 主动退出登录：只关掉免登录，下次必须手动点一次登录；
    /// 勾了「记住密码」就把账号密码留着（回登录页直接回填），没勾才连密码一起清。
    private func forgetCredentials() {
        UserDefaults.standard.set(false, forKey: "acc.autologin")
        autoLogin = false
        if !LoginRemember.isOn {
            AccKeychain.remove("pwd")
            UserDefaults.standard.removeObject(forKey: "acc.rememberAccount")
        }
    }

    /// 滑块验证通过后带 token 重试登录
    func submitCaptcha(_ token: String) {
        needCaptcha = false
        loginMessage = nil
        login(password: pendingPwd, cap: token)
    }

    func cancelForce() {
        needForce = false
        loginMessage = nil
    }
    func logout() {
        stopKeepAlive()
        sessionPwd = ""
        forgetCredentials()
        AdminSession.shared.reset(clearCredential: true)
        WebController.shared.logout {
            self.resetSessionModels()
            FileStore.shared.setUser("")
            self.sessionName = ""
            self.tab = 0
            self.phase = .login
            WebController.shared.loadPath("/login")
        }
    }

    /// 登录成功 / 退出登录时统一重置各会话模型，确保不残留上一个用户的信息
    private func resetSessionModels() {
        ChkModel.shared.resetForSession()
        ReportModel.shared.resetForSession()
        AdminSession.shared.reset()
        AdminStore.shared.reset()
        FilesStore.shared.reset()
        NoticeStore.shared.reset()
    }

    // MARK: - 权限

    /// 登录响应用的就是站点返回的 rep/chk/cmp/three
    private func applyLoginPerms(_ body: [String: Any]) {
        let admin = (role == "admin") || ((body["role"] as? String) == "admin")
        func on(_ k: String) -> Bool { admin || ((body[k] as? Bool) ?? ((body[k] as? NSNumber)?.boolValue ?? false)) }
        perms = Perms(chk: on("chk"), cmp: on("cmp"), rep: on("rep"), three: on("three"), loaded: true)
    }

    /// 向站点重新拉一次会话与权限（登录后、切 Tab、保活时都会刷）
    func refreshPerms() {
        WebController.shared.fetchSession { [weak self] d in
            guard let self = self, let d = d else { return }
            if let n = d["name"] as? String, !n.isEmpty {
                self.sessionName = n
                // 账号名是管理接口的必填项：拿到就落盘，冷启动第一帧也能判定身份
                UserDefaults.standard.set(n, forKey: "acc.account")
                // 顺手把管理员会话建好（本机没密码时什么都不做，入口页再兜底）
                AdminSession.shared.configure(n, password: self.sessionPwd)
            }
            if let r = d["role"] as? String, !r.isEmpty { self.role = r }
            func on(_ k: String) -> Bool { (d[k] as? Bool) ?? false }
            self.perms = Perms(chk: on("chk"), cmp: on("cmp"), rep: on("rep"), three: on("three"), loaded: true)
            #if DEBUG
            // 权限界面自测：只开附表核查，其余三项锁定（-permTest）
            if ProcessInfo.processInfo.arguments.contains("-permTest") {
                self.role = "user"
                self.perms = Perms(chk: true, cmp: false, rep: false, three: false, loaded: true)
            }
            #endif
#if DEBUG
                if ProcessInfo.processInfo.arguments.contains("-uiDebug") {
                    print("[perm] role=\(self.role) chk=\(self.canChk) cmp=\(self.canCmp) rep=\(self.canRep) three=\(self.canThree)")
                }
#endif
        }
    }

    #if DEBUG
    /// 自测「全局设置 → 返回 → 网页版（完整功能）」这条路径：-autoFull
    private func runDebugWebFlowIfNeeded() {
        guard ProcessInfo.processInfo.arguments.contains("-autoFull") else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.5) {
            print("[full] open panel")
            self.openPanel("btnNotice")
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 6.0) {
            print("[full] close panel (exit web)")
            self.closeWebMode()
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 8.0) {
            print("[full] open full site")
            self.openFullSite()
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 11.0) {
            let js = """
            (function(){
              var out = [];
              ['chkSec','cmpSec','repSec','lnav'].forEach(function(id){
                var e = document.getElementById(id);
                out.push(id + ':' + (e ? (e.getClientRects().length > 0 ? 'vis' : 'hid') : 'none'));
              });
              out.push('topbar:' + (function(){ var b = document.querySelector('header.topbar'); return b && b.getClientRects().length > 0 ? 'vis' : 'hid'; })());
              out.push('full:' + (document.documentElement.getAttribute('data-acc-full') || '-'));
              return out.join(' ');
            })()
            """
            WebController.shared.js(js) { r in print("[full] dom " + String(describing: r)) }
            WebController.shared.js("(function(){ var e=document.getElementById('cmpSec'); if(e) e.scrollIntoView(); return true; })()")
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 14.0) {
            print("[full] exit full")
            self.closeWebMode()
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 16.0) {
            let js = """
            (function(){
              var out = [];
              ['chkSec','cmpSec'].forEach(function(id){
                var e = document.getElementById(id);
                out.push(id + ':' + (e ? (e.getClientRects().length > 0 ? 'vis' : 'hid') : 'none'));
              });
              out.push('topbar:' + (function(){ var b = document.querySelector('header.topbar'); return b && b.getClientRects().length > 0 ? 'vis' : 'hid'; })());
              out.push('full:' + (document.documentElement.getAttribute('data-acc-full') || '-'));
              var m = 0; document.querySelectorAll('.mask').forEach(function(x){ if(!x.classList.contains('hide')) m++; });
              out.push('masks:' + m);
              return out.join(' ');
            })()
            """
            WebController.shared.js(js) { r in print("[full] after-exit " + String(describing: r)) }
        }
    }
    #endif

    /// 统一的「没开通」提示
    func deniedTip(_ module: String) {
        ToastHub.shared.show("当前账号未开通「" + module + "」权限，请联系管理员开通")
    }

    // MARK: - 导航

    func select(tab index: Int) {
        if index == 0, !canChk { deniedTip("附表核查"); return }
        if index == 1, !canCmp { deniedTip("报告核对"); return }
        switchTab(index)
    }

    private func switchTab(_ index: Int) {
        tab = index
        switch index {
        case 0:
            Haptics.select()
            WebController.shared.setModule("chk")
        case 1:
            Haptics.select()
            WebController.shared.setModule("cmp")
        default:
            Haptics.select()
        }
    }

    /// 从「设置」里打开站点的某个浮层（全局设置、诊断、日志……）
    func openPanel(_ id: String) {
        // 只切到网页层，不动底部 Tab：关闭网页版后仍回到原来的页面（例如「设置」）
        webMode = true
        webFull = false
        // 之前可能刚用过「完整功能」，先恢复成单模块视图，浮层才不会被顶栏/全模块挤乱
        WebController.shared.exitFullSite()
        WebController.shared.setModule("chk")
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.28) {
            WebController.shared.click(id: id)
        }
    }

    /// 「设置 → 网页版（完整功能）」：整页网页版，站点自己的顶栏、模块导航、浮层都可用
    func openFullSite() {
        webMode = true
        webFull = true
        WebController.shared.enterFullSite()
    }

    /// 退出网页层（悬浮「退出网页版」按钮）
    func closeWebMode() {
        WebController.shared.exitFullSite()
        webMode = false
        webFull = false
    }

    // MARK: - 主题

    func setTheme(_ k: String) {
        theme = k
        UserDefaults.standard.set(k, forKey: "acc.theme")
        WebController.shared.applyTheme(k)
    }

    // MARK: - 账号自助

    func changePassword(old: String, new: String, done: @escaping (String?) -> Void) {
        guard !old.isEmpty, !new.isEmpty else { done("请输入原密码与新密码"); return }
        let isAdmin = (role == "admin")
        let body: [String: Any] = isAdmin
            ? ["action": "adminpwd", "admName": sessionName, "admPwd": old, "newPwd": new]
            : ["action": "selfpwd", "name": sessionName, "oldPwd": old, "newPwd": new]
        WebController.shared.request("/api/users", method: "POST", body: body) { status, res in
            let d = (res as? [String: Any]) ?? [:]
            if status == 200 {
                done(nil)
            } else if status == 401 {
                done("原密码不正确")
            } else if status == 400 {
                let e = (d["error"] as? String) ?? ""
                done(e == "pwd rule" ? "新密码不符合站点密码规则" : (e.isEmpty ? "参数不合法" : e))
            } else if status == 404 {
                done("管理员账号不支持在这里改密码")
            } else {
                done((d["error"] as? String) ?? "修改失败（\(status)）")
            }
        }
    }

    func changeName(newName: String, pwd: String, done: @escaping (String?) -> Void) {
        guard !newName.isEmpty, !pwd.isEmpty else { done("请输入新用户名与密码"); return }
        let body: [String: Any] = ["action": "selfname", "name": sessionName, "pwd": pwd, "newName": newName]
        WebController.shared.request("/api/users", method: "POST", body: body) { status, res in
            let d = (res as? [String: Any]) ?? [:]
            if status == 200 {
                let n = (d["name"] as? String) ?? newName
                self.sessionName = n
                UserDefaults.standard.set(n, forKey: "acc.account")
                done(nil)
            } else if status == 401 {
                done("密码不正确")
            } else if status == 409 {
                done("该用户名已被占用")
            } else if status == 400 {
                let e = (d["error"] as? String) ?? ""
                switch e {
                case "reserved": done("这个用户名保留给管理员，换一个")
                case "name rule": done("用户名需 2～24 位，可用中英文、数字、下划线、点、横线")
                case "name too long": done("用户名太长")
                default: done(e.isEmpty ? "新用户名不合法" : e)
                }
            } else {
                done((d["error"] as? String) ?? "修改失败（\(status)）")
            }
        }
    }
}

import Foundation
import Combine

/// 三条线路 + 启动探活 + 原生登录态
@MainActor
final class AppModel: ObservableObject {

    /// 线路优先级：v4 优先，其余只作为自动兜底（界面上不提供手动选择）
    static let v4Host = "https://acc.v4.240513.xyz:6"
    static let anyHost = "https://acc.240513.xyz"
    static let v6Host = "https://acc.v6.240513.xyz:8"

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
    @Published var role: String = ""
    @Published var loginMessage: String?
    @Published var loginBusy = false
    @Published var needForce = false
    @Published var needCaptcha = false
    private var pendingPwd = ""

    /// 主题：light / dark / auto（同时作用于原生界面与网页）
    @Published var theme: String = UserDefaults.standard.string(forKey: "acc.theme") ?? "light"

    /// 临时切到完整的网页版（原生还没覆盖到的表单，比如一键生成报告）
    @Published var webMode = false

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
    }

    var baseLabel: String {
        guard let b = base, let u = URL(string: b) else { return "未连接" }
        return u.host ?? b
    }

    /// 供「设置」页脚显示
    var versionText: String {
        let v = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "3.0.0"
        let b = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "300"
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

    func stopMonitor() {
        monitor?.cancel()
        monitor = nil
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
            WebController.shared.fetchSession { [weak self] name, role in
                guard let self = self else { return }
                if let n = name, !n.isEmpty { self.sessionName = n }
                if let r = role { self.role = r }
            }
            WebController.shared.applyTheme(theme)
            startMonitor()
            UpdateCenter.shared.autoCheckAfterLogin()
            if tab == 0 { WebController.shared.setModule("chk") }
            else if tab == 1 { WebController.shared.setModule("cmp") }
        case .login:
            loginBusy = false
            sessionName = ""
            phase = .login
        case .other:
            if phase == .loading { phase = .ready }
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
                UserDefaults.standard.set(name, forKey: "acc.account")
                self.needForce = false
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

    func openSiteLoginPage() {
        phase = .loading
        WebController.shared.loadPath("/login")
    }

    func logout() {
        WebController.shared.logout {
            self.sessionName = ""
            self.tab = 0
            self.phase = .login
            WebController.shared.loadPath("/login")
        }
    }

    // MARK: - 导航

    func select(tab index: Int) {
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
        WebController.shared.setModule("chk")
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.28) {
            WebController.shared.click(id: id)
        }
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

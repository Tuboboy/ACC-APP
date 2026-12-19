import Foundation

/// 全局设置的数据层：全部走站点 JSON 接口（会话 Cookie 有效即可，管理端接口认管理员会话）
@MainActor
final class SettingsStore: ObservableObject {

    @Published var busy = false
    @Published var toast: String?
    @Published var error: String?

    // 会话策略
    @Published var secLoaded = false
    @Published var slide = true
    @Published var maxPerUser = 300
    @Published var trashDays = 15
    @Published var pwdMin = 6

    // 站点名称
    @Published var siteLoaded = false
    @Published var homeName = ""
    @Published var loginName = ""
    @Published var tabName = ""

    // 模板与水印
    @Published var tplLoaded = false
    @Published var wmOn = true
    @Published var wmText = ""
    @Published var wmColor = "#f2f2f2"
    @Published var wmSize = 110
    @Published var wmOpacity = 100
    @Published var wmAngle = 315
    @Published var chkVersions: [[String: Any]] = []
    @Published var cmpVersions: [[String: Any]] = []
    @Published var chkDef = ""
    @Published var cmpDef = ""

    // 回收站
    @Published var trashLoaded = false
    @Published var trashFiles: [[String: Any]] = []
    @Published var trashAccounts: [[String: Any]] = []
    @Published var keepDays = 15

    // MARK: - 工具

    private func num(_ d: [String: Any], _ k: String, _ dv: Int = 0) -> Int {
        (d[k] as? NSNumber)?.intValue ?? dv
    }

    private func str(_ d: [String: Any], _ k: String, _ dv: String = "") -> String {
        (d[k] as? String) ?? dv
    }

    /// 直连管理接口（不再经网页 fetch）；管理凭据取当前登录态
    private func get(_ path: String, _ done: @escaping ([String: Any]) -> Void) {
        Task { @MainActor in
            do {
                let d = try await AdminAPI.call(path)
                done(d)
            } catch {
                self.error = SettingsStore.reason(error)
            }
        }
    }

    /// 可以 await 的写请求：成功返回服务端字典，失败写入 error 并返回 nil
    private func postAsync(_ path: String, _ body: [String: Any]) async -> [String: Any]? {
        busy = true
        error = nil
        var payload = body
        if let who = AdminAPI.current {
            payload["admName"] = who.name
            payload["admPwd"] = who.pwd
        }
        defer { busy = false }
        do {
            return try await AdminAPI.call(path, method: "POST", body: payload)
        } catch {
            self.error = SettingsStore.reason(error)
            return nil
        }
    }

    static func reason(_ e: Error) -> String {
        if case AdminAPI.Failure.http(let code, _)? = e as? AdminAPI.Failure {
            switch code {
            case 401: return "需要管理员权限，或登录口令不正确"
            case 409: return "该账号已存在"
            case 400: return "参数不合法"
            default: return "服务器返回 HTTP \(code)"
            }
        }
        return (e as? LocalizedError)?.errorDescription ?? "\(e)"
    }


    // MARK: - 会话策略

    func loadSec() {
        get("/api/seccfg") { d in
            let cfg = (d["cfg"] as? [String: Any]) ?? [:]
            self.slide = self.num(cfg, "slide", 1) != 0
            self.maxPerUser = self.num(cfg, "maxPerUser", 300)
            self.trashDays = self.num(cfg, "trashDays", 15)
            self.pwdMin = self.num(cfg, "pwdMin", 6)
            self.secLoaded = true
        }
    }

    @discardableResult
    func saveSec() async -> Bool {
        await postAsync("/api/seccfg", ["cfg": ["slide": slide ? 1 : 0,
                                                "maxPerUser": maxPerUser,
                                                "trashDays": trashDays,
                                                "pwdMin": pwdMin]]) != nil
    }

    // MARK: - 站点名称

    func loadSite() {
        get("/api/site") { d in
            let site = (d["site"] as? [String: Any]) ?? [:]
            self.homeName = self.str((site["home"] as? [String: Any]) ?? [:], "name")
            self.loginName = self.str((site["login"] as? [String: Any]) ?? [:], "name")
            self.tabName = self.str((site["tab"] as? [String: Any]) ?? [:], "name")
            self.siteLoaded = true
        }
    }

    @discardableResult
    func saveSite() async -> Bool {
        await postAsync("/api/site", ["site": ["home": ["name": homeName],
                                               "login": ["name": loginName],
                                               "tab": ["name": tabName]]]) != nil
    }

    // MARK: - 模板与水印

    func loadTpl() {
        get("/api/tpl") { d in
            let tpl = (d["tpl"] as? [String: Any]) ?? [:]
            let chk = (tpl["chk"] as? [String: Any]) ?? [:]
            let cmp = (tpl["cmp"] as? [String: Any]) ?? [:]
            self.chkVersions = (chk["versions"] as? [[String: Any]]) ?? []
            self.cmpVersions = (cmp["versions"] as? [[String: Any]]) ?? []
            self.chkDef = self.str(chk, "def")
            self.cmpDef = self.str(cmp, "def")
            let wm = (tpl["wm"] as? [String: Any]) ?? [:]
            self.wmOn = (self.num(wm, "on", 1) != 0)
            self.wmText = self.str(wm, "text", "AI辅助核查，仅供参考")
            self.wmColor = self.str(wm, "color", "#f2f2f2")
            self.wmSize = self.num(wm, "size", 110)
            self.wmOpacity = self.num(wm, "opacity", 100)
            self.wmAngle = self.num(wm, "angle", 315)
            self.tplLoaded = true
        }
    }

    @discardableResult
    func saveWatermark() async -> Bool {
        await postAsync("/api/tpl", ["action": "wm",
                                     "wm": ["on": wmOn,
                                            "text": wmText,
                                            "color": wmColor,
                                            "size": wmSize,
                                            "opacity": wmOpacity,
                                            "angle": wmAngle]]) != nil
    }

    @discardableResult
    func setDefault(_ kind: String, _ id: String) async -> Bool {
        guard let d = await postAsync("/api/tpl", ["action": "def", "kind": kind, "id": id]) else {
            return false
        }
        applyTpl(d)
        toast = "已设为默认模板"
        return true
    }

    @discardableResult
    func deleteVersion(_ kind: String, _ id: String) async -> Bool {
        guard let d = await postAsync("/api/tpl", ["action": "del", "kind": kind, "id": id]) else {
            return false
        }
        applyTpl(d)
        toast = "已删除"
        return true
    }

    @discardableResult
    func resetKind(_ kind: String) async -> Bool {
        guard let d = await postAsync("/api/tpl", ["action": "reset", "kind": kind]) else {
            return false
        }
        applyTpl(d)
        toast = "已恢复内置默认"
        return true
    }

    private func applyTpl(_ d: [String: Any]) {
        let tpl = (d["tpl"] as? [String: Any]) ?? [:]
        let chk = (tpl["chk"] as? [String: Any]) ?? [:]
        let cmp = (tpl["cmp"] as? [String: Any]) ?? [:]
        chkVersions = (chk["versions"] as? [[String: Any]]) ?? []
        cmpVersions = (cmp["versions"] as? [[String: Any]]) ?? []
        chkDef = str(chk, "def")
        cmpDef = str(cmp, "def")
    }

    // MARK: - 回收站

    func loadTrash() {
        get("/api/trash") { d in
            self.trashFiles = (d["items"] as? [[String: Any]]) ?? []
            self.trashAccounts = (d["accounts"] as? [[String: Any]]) ?? []
            self.keepDays = self.num(d, "days", 15)
            self.trashLoaded = true
        }
    }

    @discardableResult
    func trashAction(_ action: String, kind: String, id: String, name: String) async -> Bool {
        guard await postAsync("/api/trash", ["action": action, "kind": kind, "id": id]) != nil else {
            return false
        }
        toast = action == "restore" ? "已恢复「\(name)」" : "已彻底删除「\(name)」"
        loadTrash()
        return true
    }

    // MARK: - 展示辅助

    func versionTitle(_ v: [String: Any]) -> String { str(v, "name", "未命名模板") }

    func versionTime(_ v: [String: Any]) -> String {
        let ts = (v["ts"] as? NSNumber)?.doubleValue ?? 0
        guard ts > 0 else { return "" }
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd HH:mm"
        return f.string(from: Date(timeIntervalSince1970: ts / 1000))
    }

    func sizeText(_ bytes: Int) -> String {
        if bytes <= 0 { return "—" }
        if bytes < 1024 { return "\(bytes) B" }
        if bytes < 1024 * 1024 { return String(format: "%.0f KB", Double(bytes) / 1024) }
        return String(format: "%.1f MB", Double(bytes) / 1024 / 1024)
    }

    func leftText(_ d: [String: Any]) -> String {
        let left = (d["left"] as? NSNumber)?.doubleValue ?? 0
        if left <= 0 { return "即将清理" }
        let days = Int(left / 86400000)
        if days >= 1 { return "剩 \(days) 天" }
        return "剩 \(max(1, Int(left / 3600000))) 小时"
    }

    func kindText(_ d: [String: Any]) -> String {
        switch str(d, "kind") {
        case "src": return "附表原件"
        case "report": return "报告文件"
        case "history": return "核查记录"
        default: return "账号"
        }
    }
}

import Foundation

/// 报告取数（服务端）
///
/// 「一键生成报告」里的报告要素（送审/审定/审减、设计费、监理费、审计费、参建单位、
/// 结算规模、审减原因）原先由 App 本地逐表汇总。现在改成和核查判定同一套模式：
/// 客户端把已解析的网格 `POST /api/rep { grid }` 上传，服务端按统一口径汇总后返回，
/// App 只负责展示。服务端接口由 `server/srv-rep.js` 提供（接入说明见
/// `docs/server-rep-api.md`），口径与网页端 `__repCollect` 完全一致。
///
/// 兼容：服务端还没装这个接口时（404/405），本次运行内标记为不可用，静默回退到本地
/// 口径（`ChkEngine.collectRep`），App 功能不受影响，装好服务端后无需重新发版。
enum RepServer {

    /// 本次运行是否还尝试服务端取数（接口不存在就关掉，避免每次都等超时）
    private(set) static var available = true
    /// 最近一次取数来源说明，给界面显示
    private(set) static var lastNote = ""

    static func reset() {
        available = true
        lastNote = ""
    }

    /// 服务端取数；返回 nil 表示不可用/失败，调用方回退本地口径
    static func fetch(grid: [String: [[JVal]]]) async -> RepData? {
        guard available else { return nil }
        let body: [String: Any] = ["grid": ChkServer.jsonGrid(grid)]

        var (code, obj, msg) = await ReportPack.request("/api/rep", method: "POST",
                                                       body: body, timeout: 12)
        if code == 401 {
            let fresh = await ReportPack.refreshSid()
            if !fresh.isEmpty {
                (code, obj, msg) = await ReportPack.request("/api/rep", method: "POST",
                                                           body: body, timeout: 12)
            }
        }
        if code == 404 || code == 405 {
            available = false
            lastNote = ""
            return nil
        }
        guard code == 200,
              let d = obj as? [String: Any],
              (d["ok"] as? Bool) != false,
              let data = d["data"] as? [String: Any] else {
            lastNote = msg.isEmpty ? "服务端取数失败（HTTP \(code)）" : "服务端取数失败：" + msg
            return nil
        }
        guard let rep = map(data) else {
            lastNote = "服务端返回的报告数据格式不认识（可能是版本不匹配）"
            return nil
        }
        lastNote = ""
        return rep
    }

    // MARK: 数据还原

    private static func num(_ v: Any?) -> Double {
        if let n = v as? NSNumber { return n.doubleValue }
        if let d = v as? Double { return d }
        if let s = v as? String, let d = Double(s) { return d }
        return 0
    }

    private static func map(_ d: [String: Any]) -> RepData? {
        guard d["count"] != nil || d["codes"] != nil else { return nil }
        var r = RepData()
        r.codes = (d["codes"] as? [String]) ?? []
        r.names = (d["names"] as? [String]) ?? []
        r.count = r.codes.count
        r.firstName = (d["firstName"] as? String) ?? ""

        r.submit = num(d["submit"])
        r.audit = num(d["audit"])
        r.bear = num(d["bear"])
        r.designSubmit = num(d["designSubmit"])
        r.designAudit = num(d["designAudit"])
        r.supSubmit = num(d["supSubmit"])
        r.supAudit = num(d["supAudit"])
        r.cut = num(d["cut"])
        r.designCut = num(d["designCut"])
        r.supCut = num(d["supCut"])
        r.submitAll = num(d["submitAll"])
        r.auditAll = num(d["auditAll"])
        r.cutAll = num(d["cutAll"])
        r.finalAll = num(d["finalAll"])
        r.feeAll = num(d["feeAll"])

        if let p = d["parties"] as? [String: [String]] {
            for k in ["施工", "设计", "监理"] { r.parties[k] = p[k] ?? [] }
        }
        if let rs = d["reasons"] as? [String: Any] {
            var out: [String: Double] = [:]
            for (k, v) in rs {
                let x = num(v)
                if x != 0 { out[k] = x }
            }
            r.reasons = out
        }
        if let sc = d["scale"] as? [String: Any] {
            r.scale.tr = num(sc["tr"])
            r.scale.cap = num(sc["cap"])
            r.scale.line10 = num(sc["line10"])
            r.scale.cable = num(sc["cable"])
            r.scale.line04 = num(sc["line04"])
            r.scale.tower = num(sc["tower"])
            r.scale.pile = num(sc["pile"])
            r.scale.power = num(sc["power"])
            r.scale.area = num(sc["area"])
            r.scale.extra = (sc["extra"] as? [String]) ?? []
        }
        return r
    }
}

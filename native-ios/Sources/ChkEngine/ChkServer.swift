import Foundation

/// 服务端核查判定
///
/// 站点 v1.9.210 起，九组核查口径（编码一致性、费用一致性、审减勾稽、审计费、
/// 审减原因、结算规模、甲供物资、废旧物资、其他事项规范性）全部在服务端执行：
/// `POST /api/check/sheet { grid, cfg, man } → { ok, res, fallback, groupMeta, sig, ms }`。
/// App 侧只做三件事：把工作簿解析成网格、把网格发上去、把结论渲染出来。
///
/// 这样服务端改判定口径（例如 1.9.232 逻辑06 新增成对校验），iOS 立即可用，
/// 不会再出现「网页判不通过、iOS 判通过」。
enum ChkServer {

    /// 解析后的待判定工作簿：网格直接按服务端入参口径（表名 → 二维数组）
    struct Plan {
        let fileName: String
        let grid: [String: [[JVal]]]
        let sheetNames: [String]
    }

    enum Failure: LocalizedError {
        case parse(String)
        case notLoggedIn
        case server(String)
        case badPayload
        case network(String)

        var errorDescription: String? {
            switch self {
            case .parse(let m): return "解析失败：" + m
            case .notLoggedIn: return "核查判定统一走服务端，当前登录状态无效，请重新登录后再核查"
            case .server(let m): return "服务端判定失败：" + m
            case .badPayload: return "服务端返回的数据格式不认识（可能是版本不匹配）"
            case .network(let m): return "连不上判定服务：" + m
            }
        }
    }

    // MARK: 解析

    static func parse(fileName: String, bytes: [UInt8]) throws -> Plan {
        let wb: XLSXWorkbook
        do {
            wb = try XLSXWorkbook(bytes: bytes)
        } catch {
            throw Failure.parse(String(describing: error))
        }
        // 服务端按「标准表名」直接取表（grid[SHEET.summary] 这种），
        // 所以这里必须按网页端 loadSheet 的口径做一次表名归一：先原名精确命中，
        // 再退化成「去空白后同名」。否则表名带空格 / 全角空格的正常附表会被判成缺表。
        var grid: [String: [[JVal]]] = [:]
        var names: [String] = []
        for c in canonicalNames {
            if let rows = wb.sheets[c] {
                grid[c] = rows; names.append(c)
                continue
            }
            if let hit = wb.order.first(where: { norm($0) == norm(c) }), let rows = wb.sheets[hit] {
                grid[c] = rows; names.append(c)
            }
        }
        if grid.isEmpty {
            // 一张都没对上：按原名全量上传，让服务端按它自己的口径报缺表，而不是传空网格
            for n in wb.order { grid[n] = wb.sheets[n] ?? [] }
            names = wb.order
        }
        return Plan(fileName: fileName, grid: grid, sheetNames: names)
    }

    /// 服务端认识的 20 张标准表名（与 srv-check.js 的 SHEET / 网页端 SHEET 一致）
    static let canonicalNames: [String] = [
        Sh.summary, Sh.design, Sh.sup, Sh.reason, Sh.geo, Sh.quota, Sh.qty,
        Sh.matA, Sh.matB, Sh.boqQty, Sh.boqFeat, Sh.boqIn, Sh.boqOut, Sh.boqTemp,
        Sh.change, Sh.scrap, Sh.other, Sh.scale, Sh.fee, Sh.sel
    ]

    private static func norm(_ s: String) -> String {
        s.replacingOccurrences(of: "\\s", with: "", options: .regularExpression)
    }

    // MARK: 判定

    static func analyze(_ plan: Plan, cfg: ChkCfg) async throws -> ChkResult {
        let body: [String: Any] = [
            "grid": jsonGrid(plan.grid),
            "cfg": [
                "amtTol": cfg.amtTol,
                "feeTol": cfg.feeTol,
                "basicRate": cfg.basicRate,
                "cutRate": cfg.cutRate,
                "discount": cfg.discount,
                "minFee": cfg.minFee,
                "matPrefix": cfg.matPrefix,
                "matTypes": cfg.matTypes
            ],
            // 送审金额一致性（逻辑09 第②项）：App 侧没有「任务安排表比对」结果时传空数组，
            // 与服务端「没做过比对就不判这一条」的口径一致
            "man": [[String: Any]]()
        ]
        var (code, obj, msg) = await ReportPack.request("/api/check/sheet", method: "POST",
                                                       body: body, timeout: 120)
        if code == 401 {
            // 会话滑动过期：向页面要一次最新 sid（同时续期）再重试一次，别直接判失败
            let fresh = await ReportPack.refreshSid()
            if !fresh.isEmpty {
                (code, obj, msg) = await ReportPack.request("/api/check/sheet", method: "POST",
                                                           body: body, timeout: 120)
            }
            if code == 401 { throw Failure.notLoggedIn }
        }
        guard code == 200, let d = obj as? [String: Any] else {
            throw Failure.network(msg.isEmpty ? "HTTP \(code)" : msg)
        }
        if (d["ok"] as? Bool) == false {
            throw Failure.server((d["error"] as? String) ?? "服务端拒绝判定")
        }
        guard let res = d["res"] as? [String: Any] else { throw Failure.badPayload }
        return map(res, fileName: plan.fileName)
    }

    // MARK: 网格 → JSON

    static func jsonGrid(_ grid: [String: [[JVal]]]) -> [String: [[Any]]] {
        var out: [String: [[Any]]] = [:]
        for (name, rows) in grid {
            out[name] = rows.map { row in row.map(jsonValue) }
        }
        return out
    }

    private static func jsonValue(_ v: JVal) -> Any {
        switch v {
        case .null: return NSNull()
        case .str(let s): return s
        case .bool(let b): return b
        case .num(let d):
            // JSON 不能表示 NaN / Infinity，按空值上传（服务端 nv() 同样按 0 处理）
            return d.isFinite ? d : NSNull()
        }
    }

    // MARK: 结论 → 界面模型

    private static func intOf(_ v: Any?) -> Int {
        if let n = v as? NSNumber { return n.intValue }
        if let d = v as? Double { return Int(d) }
        if let s = v as? String, let d = Double(s) { return Int(d) }
        return 0
    }

    private static func map(_ res: [String: Any], fileName: String) -> ChkResult {
        var out = ChkResult()
        out.fileName = fileName

        if let list = res["projects"] as? [[String: Any]] {
            out.projects = list.map { p in
                var proj = ChkProject(code: (p["code"] as? String) ?? "",
                                      name: (p["name"] as? String) ?? "")
                if let gs = p["gstat"] as? [String: Any] {
                    for (k, v) in gs {
                        guard let id = Int(k), let m = v as? [String: Any] else { continue }
                        proj.gstat[id] = (total: intOf(m["total"]), fail: intOf(m["fail"]))
                    }
                }
                if let ps = p["probs"] as? [[String: Any]] {
                    proj.probs = ps.compactMap { x in
                        let g = intOf(x["group"])
                        guard g > 0 else { return nil }
                        return ChkProbRaw(group: g,
                                          item: (x["item"] as? String) ?? "",
                                          detail: (x["detail"] as? String) ?? "")
                    }
                }
                proj.itemsTotal = intOf(p["itemsTotal"])
                proj.itemsFail = intOf(p["itemsFail"])
                return proj
            }
        }
        if let list = res["tableIssues"] as? [[String: Any]] {
            out.tableIssues = list.map {
                ChkTableIssue(sheet: ($0["sheet"] as? String) ?? "",
                              type: ($0["type"] as? String) ?? "",
                              detail: ($0["detail"] as? String) ?? "")
            }
        }
        if let list = res["risks"] as? [[String: Any]] {
            out.risks = list.map {
                ChkRiskRaw(type: ($0["type"] as? String) ?? "",
                           text: ($0["text"] as? String) ?? "")
            }
        }
        if let o = res["origin"] as? [String: Any] {
            out.origin = (verdict: (o["verdict"] as? String) ?? "",
                          count: (o["count"] as? NSNumber)?.doubleValue ?? 0)
        }
        out.probCount = intOf(res["probCount"])
        out.failProjects = intOf(res["failProjects"])
        out.itemsAll = intOf(res["itemsAll"])
        out.itemsFailAll = intOf(res["itemsFailAll"])
        return out
    }
}

import Foundation

// MARK: - 线路与网络探测（与 iOS 端一致：优先 IPv6，多线路兜底）

struct MacLine: Identifiable, Hashable {
    let id: String
    let url: String
    let label: String
    var ms: Int = -1
    var ok = false
    var version = ""

    var msText: String { ok ? "\(ms) ms" : "—" }
}

final class MacNet: ObservableObject {
    static let shared = MacNet()

    @Published var lines: [MacLine] = [
        MacLine(id: "v4", url: "https://acc.v4.240513.xyz:6", label: "电信线路"),
        MacLine(id: "v6", url: "https://acc.v6.240513.xyz:8", label: "联通线路"),
        MacLine(id: "os", url: "https://acc.240513.xyz", label: "海外线路"),
    ]
    @Published var base: String = "https://acc.v4.240513.xyz:6"
    @Published var hasIPv6 = false
    @Published var testing = false
    @Published var note = ""

    private let session: URLSession = {
        let c = URLSessionConfiguration.ephemeral
        c.timeoutIntervalForRequest = 8
        c.timeoutIntervalForResource = 10
        c.requestCachePolicy = .reloadIgnoringLocalCacheData
        return URLSession(configuration: c)
    }()

    init() {
        refreshIPv6()
    }

    // MARK: IPv6 是否可用

    func refreshIPv6() {
        hasIPv6 = Self.scanIPv6()
    }

    static func scanIPv6() -> Bool {
        var list: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&list) == 0, let first = list else { return false }
        defer { freeifaddrs(list) }
        var p = first
        while true {
            let flags = Int32(p.pointee.ifa_flags)
            if let addr = p.pointee.ifa_addr, (flags & IFF_UP) != 0, (flags & IFF_LOOPBACK) == 0 {
                if addr.pointee.sa_family == UInt8(AF_INET6) {
                    var buf = [CChar](repeating: 0, count: Int(NI_MAXHOST))
                    let r = getnameinfo(addr, socklen_t(addr.pointee.sa_len),
                                        &buf, socklen_t(buf.count), nil, 0, NI_NUMERICHOST)
                    if r == 0 {
                        let s = String(cString: buf).lowercased()
                        if !s.hasPrefix("fe80") && s != "::1" {
                            return true
                        }
                    }
                }
            }
            guard let next = p.pointee.ifa_next else { break }
            p = next
        }
        return false
    }

    /// 有 IPv6 时优先联通（v6）线路，否则优先电信（v4）
    func pickBase() {
        let order = hasIPv6 ? ["v6", "v4", "os"] : ["v4", "os", "v6"]
        for k in order {
            if let l = lines.first(where: { $0.id == k }), l.ok {
                base = l.url
                return
            }
        }
        base = "https://acc.v4.240513.xyz:6"
    }

    // MARK: 探测

    func probeAll(_ done: (() -> Void)? = nil) {
        if testing { return }
        testing = true
        note = "正在检测线路…"
        refreshIPv6()
        let group = DispatchGroup()
        for l in lines {
            group.enter()
            probe(l) { _ in group.leave() }
        }
        group.notify(queue: .main) {
            self.testing = false
            self.pickBase()
            let okN = self.lines.filter { $0.ok }.count
            self.note = okN > 0 ? "可用线路 \(okN) 条，当前用 " + self.labelOf(self.base)
                                : "所有线路都不通，检查网络或稍后重试"
            done?()
        }
    }

    func labelOf(_ url: String) -> String {
        lines.first(where: { $0.url == url })?.label ?? url
    }

    func probe(_ line: MacLine, _ done: @escaping (Bool) -> Void) {
        guard let u = URL(string: line.url + "/api/ping") else {
            done(false)
            return
        }
        var req = URLRequest(url: u)
        req.setValue("AiChaCha", forHTTPHeaderField: "User-Agent")
        let t0 = Date()
        session.dataTask(with: req) { data, resp, _ in
            let ms = Int(Date().timeIntervalSince(t0) * 1000)
            let code = (resp as? HTTPURLResponse)?.statusCode ?? -1
            var ver = ""
            if let d = data, let obj = try? JSONSerialization.jsonObject(with: d) as? [String: Any] {
                ver = (obj["ver"] as? String) ?? ""
            }
            let ok = code == 200
            DispatchQueue.main.async {
                if let i = self.lines.firstIndex(where: { $0.id == line.id }) {
                    self.lines[i].ms = ms
                    self.lines[i].ok = ok
                    self.lines[i].version = ver
                }
                done(ok)
            }
        }.resume()
    }
}

import Foundation

/// 三条线路 + 启动探活（哪条最快能通就用哪条）
@MainActor
final class AppModel: ObservableObject {

    static let hosts: [String] = [
        "https://acc.240513.xyz",
        "https://acc.v4.240513.xyz:6",
        "https://acc.v6.240513.xyz:8"
    ]

    enum Phase: Equatable {
        case probing
        case loading
        case ready
        case failed
    }

    @Published var phase: Phase = .probing
    @Published var base: String?
    @Published var latency: [String: Int] = [:]
    @Published var failReason: String?

    private static let session: URLSession = {
        let cfg = URLSessionConfiguration.ephemeral
        cfg.timeoutIntervalForRequest = 4
        cfg.timeoutIntervalForResource = 6
        cfg.waitsForConnectivity = false
        cfg.requestCachePolicy = .reloadIgnoringLocalAndRemoteCacheData
        cfg.httpAdditionalHeaders = [
            "User-Agent": "Mozilla/5.0 (iPhone; CPU iPhone OS 17_0 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Mobile/15E148",
            "Accept": "text/html,application/xhtml+xml,application/xml;q=0.9,*/*;q=0.8"
        ]
        return URLSession(configuration: cfg)
    }()

    var baseLabel: String {
        guard let b = base, let u = URL(string: b) else { return "未连接" }
        return u.host ?? b
    }

    func start() {
        phase = .probing
        failReason = nil
        Task { await probe() }
    }

    func use(_ host: String) {
        base = host
        phase = .loading
        UserDefaults.standard.set(host, forKey: "acc.base")
        UserDefaults.standard.set(Date().timeIntervalSince1970, forKey: "acc.baseAt")
        WebController.shared.switchLine(to: host)
    }

    func probe() async {
        let defaults = UserDefaults.standard
        if let cached = defaults.string(forKey: "acc.base"),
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
        await withTaskGroup(of: (String, Int?).self) { group in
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
        req.cachePolicy = .reloadIgnoringLocalAndRemoteCacheData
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
}

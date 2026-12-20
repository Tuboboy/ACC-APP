import Foundation
import Network

/// 系统级网络状态：飞行模式 / 无网络时立刻知道，恢复后立刻回连
final class NetworkMonitor: ObservableObject {

    static let shared = NetworkMonitor()

    @Published private(set) var online = true
    @Published private(set) var isCellular = false
    @Published private(set) var isLowData = false
    /// 本机当前是否拿到可用的公网/运营商 IPv6 地址（不含 fe80 链路本地）
    @Published private(set) var hasIPv6 = false

    private let monitor = NWPathMonitor()
    private let queue = DispatchQueue(label: "com.acc.tb.network")

    private init() {
        monitor.pathUpdateHandler = { [weak self] path in
            let up = (path.status == .satisfied)
            let cell = (path.usesInterfaceType(.cellular))
            let low = path.isExpensive
            let v6 = NetworkMonitor.detectIPv6()
            DispatchQueue.main.async {
                guard let self = self else { return }
                self.online = up
                self.isCellular = cell
                self.isLowData = low
                self.hasIPv6 = up && v6
            }
        }
        monitor.start(queue: queue)
        hasIPv6 = NetworkMonitor.detectIPv6()
    }

    /// 扫本机网卡，找非回环、非链路本地的 IPv6 地址
    static func detectIPv6() -> Bool {
        var addrs: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&addrs) == 0, let first = addrs else { return false }
        defer { freeifaddrs(addrs) }
        var ptr = first
        while true {
            let a = ptr.pointee
            if let sa = a.ifa_addr, sa.pointee.sa_family == UInt8(AF_INET6) {
                var host = [CChar](repeating: 0, count: Int(NI_MAXHOST))
                let len = socklen_t(sa.pointee.sa_len)
                if getnameinfo(sa, len, &host, socklen_t(host.count), nil, 0, NI_NUMERICHOST) == 0 {
                    let ip = String(cString: host)
                    let low = ip.lowercased()
                    if !low.hasPrefix("fe80") && low != "::1" && !low.hasPrefix("::") {
                        return true
                    }
                }
            }
            guard let next = a.ifa_next else { break }
            ptr = next
        }
        return false
    }
}

extension Notification.Name {
    /// 登录/请求遇到网络层失败时广播，登录页据此立刻把状态点变红
    static let accNetworkFailed = Notification.Name("com.acc.tb.networkFailed")
    /// 一键生成报告完成：object 带上明文预览地址，生成页据此关掉自己再把预览顶上来
    static let accReportDone = Notification.Name("acc.reportGen.done")
}

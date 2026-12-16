import Foundation
import Network

/// 系统级网络状态：飞行模式 / 无网络时立刻知道，恢复后立刻回连
final class NetworkMonitor: ObservableObject {

    static let shared = NetworkMonitor()

    @Published private(set) var online = true
    @Published private(set) var isCellular = false
    @Published private(set) var isLowData = false

    private let monitor = NWPathMonitor()
    private let queue = DispatchQueue(label: "com.acc.tb.network")

    private init() {
        monitor.pathUpdateHandler = { [weak self] path in
            let up = (path.status == .satisfied)
            let cell = (path.usesInterfaceType(.cellular))
            let low = path.isExpensive
            DispatchQueue.main.async {
                guard let self = self else { return }
                self.online = up
                self.isCellular = cell
                self.isLowData = low
            }
        }
        monitor.start(queue: queue)
    }
}

extension Notification.Name {
    /// 登录/请求遇到网络层失败时广播，登录页据此立刻把状态点变红
    static let accNetworkFailed = Notification.Name("com.acc.tb.networkFailed")
}

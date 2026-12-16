import Combine
import Foundation
import SwiftUI

// MARK: - 远端版本信息

struct AppRelease: Identifiable, Equatable {
    let version: String
    let notes: String
    let assetName: String
    let size: Int

    var id: String { version }

    /// 原始 GitHub 直链
    var directURL: URL? {
        URL(string: "https://github.com/Tuboboy/ACC-APP/releases/download/v\(version)-native/\(assetName)")
    }

    /// 国内优先：原始链接前加代理前缀，最后才试直连
    var mirrors: [URL] {
        guard let d = directURL?.absoluteString else { return [] }
        return [
            URL(string: "https://gh-proxy.com/" + d),
            URL(string: "https://ghproxy.net/" + d),
            URL(string: d)
        ].compactMap { $0 }
    }

    var sizeText: String {
        size > 0 ? String(format: "%.1f MB", Double(size) / 1024 / 1024) : ""
    }
}

// MARK: - 下载器（带进度，落盘到「文件 › 爱查查 › 更新」）

final class ReleaseDownloader: NSObject, URLSessionDownloadDelegate {
    var onProgress: ((Double) -> Void)?
    /// (成功后的文件地址, 失败原因)
    var onFinish: ((URL?, String?) -> Void)?

    private var session: URLSession!
    private var dest: URL
    private var finished = false

    init(destination: URL) {
        dest = destination
        super.init()
        let cfg = URLSessionConfiguration.default
        cfg.timeoutIntervalForRequest = 20
        cfg.timeoutIntervalForResource = 300
        session = URLSession(configuration: cfg, delegate: self, delegateQueue: .main)
    }

    func start(_ url: URL) {
        session.downloadTask(with: url).resume()
    }

    func cancel() {
        finished = true
        session.invalidateAndCancel()
    }

    func urlSession(_ s: URLSession, downloadTask: URLSessionDownloadTask,
                    didWriteData bytesWritten: Int64, totalBytesWritten: Int64,
                    totalBytesExpectedToWrite: Int64) {
        guard totalBytesExpectedToWrite > 0 else { return }
        let p = Double(totalBytesWritten) / Double(totalBytesExpectedToWrite)
        onProgress?(min(1, max(0, p)))
    }

    func urlSession(_ s: URLSession, downloadTask: URLSessionDownloadTask, didFinishDownloadingTo location: URL) {
        guard !finished else { return }
        finished = true
        do {
            let fm = FileManager.default
            try fm.createDirectory(at: dest.deletingLastPathComponent(), withIntermediateDirectories: true)
            if fm.fileExists(atPath: dest.path) { try fm.removeItem(at: dest) }
            try fm.moveItem(at: location, to: dest)
            onFinish?(dest, nil)
        } catch {
            onFinish?(nil, error.localizedDescription)
        }
        s.finishTasksAndInvalidate()
    }

    func urlSession(_ s: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        guard !finished else { return }
        finished = true
        if let e = error { onFinish?(nil, e.localizedDescription) }
        s.invalidateAndCancel()
    }
}

// MARK: - 更新中心

@MainActor
final class UpdateCenter: ObservableObject {

    static let shared = UpdateCenter()

    static let repoURL = URL(string: "https://github.com/Tuboboy/ACC-APP")!
    static let repoLabel = "github.com/Tuboboy/ACC-APP"

    /// 远端版本清单：GitHub API（最新，不缓存）→ jsDelivr → raw 走代理
    private static let sources: [URL] = [
        URL(string: "https://api.github.com/repos/Tuboboy/ACC-APP/releases/latest")!,
        URL(string: "https://cdn.jsdelivr.net/gh/Tuboboy/ACC-APP@main/native-ios/version.json")!,
        URL(string: "https://gh-proxy.com/https://raw.githubusercontent.com/Tuboboy/ACC-APP/main/native-ios/version.json")!
    ]

    @Published var checking = false
    @Published var release: AppRelease?          // 远端最新
    @Published var prompt: AppRelease?           // 正在弹窗提示的版本
    @Published var progress: Double?             // 下载进度 0...1
    @Published var downloadedURL: URL?
    @Published var message: String?              // 设置页展示的检查结果

    @Published private(set) var muted: Bool
    @Published private(set) var skippedVersion: String

    private var downloader: ReleaseDownloader?
    private var didAutoCheck = false
    private var autoWork: DispatchWorkItem?

    private enum K {
        static let muted = "acc.update.muted"
        static let skip = "acc.update.skipVersion"
        static let lastCheck = "acc.update.lastCheck"
    }

    private init() {
        let d = UserDefaults.standard
        muted = d.bool(forKey: K.muted)
        skippedVersion = d.string(forKey: K.skip) ?? ""
    }

    // MARK: 当前版本

    var currentVersion: String {
        Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "0.0.0"
    }

    var currentBuild: String {
        Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "0"
    }

    var hasUpdate: Bool {
        guard let rel = release else { return false }
        return UpdateCenter.isNewer(rel.version, than: currentVersion)
    }

    static func isNewer(_ a: String, than b: String) -> Bool {
        func parts(_ s: String) -> [Int] {
            s.split(separator: ".").map { Int($0.prefix(while: \.isNumber)) ?? 0 }
        }
        let x = parts(a), y = parts(b)
        for i in 0..<max(x.count, y.count) {
            let l = i < x.count ? x[i] : 0
            let r = i < y.count ? y[i] : 0
            if l != r { return l > r }
        }
        return false
    }

    // MARK: 登录后的自动检查（2 秒内弹窗）

    func autoCheckAfterLogin() {
        guard !didAutoCheck else { return }
        didAutoCheck = true
        autoWork?.cancel()
        // 先等页面稳住，再查；整体控制在 2 秒内出结果
        let work = DispatchWorkItem { [weak self] in
            Task { await self?.check(silent: true) }
        }
        autoWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.8, execute: work)
    }

    // MARK: 检查

    func check(silent: Bool = false) async {
        guard !checking else { return }
        checking = true
        if !silent { message = nil }

        for src in UpdateCenter.sources {
            if let rel = await UpdateCenter.fetch(src) {
                release = rel
                checking = false
                UserDefaults.standard.set(Date(), forKey: K.lastCheck)
                applyResult(rel, silent: silent)
                return
            }
        }
        checking = false
        if !silent { message = "检查失败，请稍后重试" }
    }

    private func applyResult(_ rel: AppRelease, silent: Bool) {
        if UpdateCenter.isNewer(rel.version, than: currentVersion) {
            message = "发现新版本 v\(rel.version)"
            guard !muted, rel.version != skippedVersion else { return }
            // 弹窗稍微延迟一点，避免和页面首屏动画打架
            let delay = silent ? 0.45 : 0
            DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in
                guard let self = self, self.prompt == nil else { return }
                self.prompt = rel
            }
        } else {
            message = "已是最新版本"
        }
    }

    private static func fetch(_ url: URL) async -> AppRelease? {
        var req = URLRequest(url: url)
        req.timeoutInterval = 8
        req.cachePolicy = .reloadIgnoringLocalCacheData
        req.setValue("application/json", forHTTPHeaderField: "Accept")
        req.setValue("AiChaCha/\(Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "0")",
                     forHTTPHeaderField: "User-Agent")
        guard let (data, resp) = try? await URLSession.shared.data(for: req),
              let http = resp as? HTTPURLResponse, http.statusCode < 400,
              let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return nil }

        // version.json：{version, notes, asset, size}
        if let v = obj["version"] as? String {
            let asset = (obj["asset"] as? String) ?? "ACC-\(v)-native-unsigned.ipa"
            return AppRelease(version: v,
                              notes: (obj["notes"] as? String) ?? "",
                              assetName: asset,
                              size: (obj["size"] as? NSNumber)?.intValue ?? 0)
        }
        // GitHub API：{tag_name, body, assets:[{name,size}]}
        if let tag = obj["tag_name"] as? String {
            let v = tag.replacingOccurrences(of: "v", with: "")
                .replacingOccurrences(of: "-native", with: "")
            let assets = obj["assets"] as? [[String: Any]] ?? []
            guard let a = assets.first(where: { ($0["name"] as? String)?.hasSuffix(".ipa") == true }) else { return nil }
            return AppRelease(version: v,
                              notes: (obj["body"] as? String) ?? "",
                              assetName: (a["name"] as? String) ?? "ACC-\(v)-native-unsigned.ipa",
                              size: (a["size"] as? NSNumber)?.intValue ?? 0)
        }
        return nil
    }

    // MARK: 弹窗里的三个选择

    func skipThisVersion() {
        if let v = prompt?.version {
            skippedVersion = v
            UserDefaults.standard.set(v, forKey: K.skip)
        }
        prompt = nil
    }

    func muteForever() {
        muted = true
        UserDefaults.standard.set(true, forKey: K.muted)
        prompt = nil
    }

    func dismissPrompt() { prompt = nil }

    // MARK: 下载

    func download() {
        guard let rel = prompt ?? release, progress == nil else { return }
        startDownload(rel, mirrorIndex: 0)
    }

    private func startDownload(_ rel: AppRelease, mirrorIndex: Int) {
        let urls = rel.mirrors
        guard mirrorIndex < urls.count else {
            progress = nil
            message = "下载失败，请检查网络后重试"
            return
        }

        let dir = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("爱查查/更新", isDirectory: true)
        let dest = dir.appendingPathComponent(rel.assetName)

        progress = 0
        downloadedURL = nil
        let d = ReleaseDownloader(destination: dest)
        downloader = d
        d.onProgress = { [weak self] p in
            Task { @MainActor in self?.progress = p }
        }
        d.onFinish = { [weak self] url, _ in
            Task { @MainActor in
                guard let self = self else { return }
                self.downloader = nil
                if let url = url {
                    self.progress = nil
                    self.downloadedURL = url
                    self.message = "已下载 v\(rel.version)"
                    Haptics.success()
                } else {
                    self.progress = nil
                    self.startDownload(rel, mirrorIndex: mirrorIndex + 1)
                }
            }
        }
        d.start(urls[mirrorIndex])
    }

    func cancelDownload() {
        downloader?.cancel()
        downloader = nil
        progress = nil
    }

    /// 把下载好的 ipa 交给系统分享面板（存到「文件」、或直接选 LCSign 签名安装）
    func shareDownloaded() {
        guard let url = downloadedURL, let data = try? Data(contentsOf: url) else { return }
        WebController.shared.shareData(data, name: url.lastPathComponent)
    }
}

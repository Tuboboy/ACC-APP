import Combine
import CryptoKit
import Foundation
import SwiftUI

// MARK: - 远端版本信息

struct AppRelease: Identifiable, Equatable {
    let version: String
    let notes: String
    let assetName: String
    let size: Int
    /// 发布页上的原始下载地址（GitHub 给的 browser_download_url 优先，拿不到才按规则拼）
    let remoteURL: String
    /// 可选：清单里声明的 SHA-256
    let sha256: String?

    var id: String { version }

    init(version: String, notes: String, assetName: String, size: Int,
         remoteURL: String = "", sha256: String? = nil) {
        self.version = version
        self.notes = notes
        self.assetName = assetName
        self.size = size
        self.remoteURL = remoteURL
        self.sha256 = sha256
    }

    /// 原始 GitHub 直链：优先用发布接口给出的地址，避免自己拼错版本号/文件名
    var directURL: URL? {
        if !remoteURL.isEmpty, let u = URL(string: remoteURL) { return u }
        return URL(string: "https://github.com/Tuboboy/ACC-APP/releases/download/v\(version)-native/\(assetName)")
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

// MARK: - 下载器（带进度与完整性校验，落盘到「文件 › 爱查查 › 更新」）

final class ReleaseDownloader: NSObject, URLSessionDownloadDelegate {
    var onProgress: ((Double) -> Void)?
    /// (成功后的文件地址, 失败原因)
    var onFinish: ((URL?, String?) -> Void)?

    private var session: URLSession!
    private var dest: URL
    private var expectedSize: Int
    private var expectedSHA: String?
    private var finished = false

    init(destination: URL, expectedSize: Int = 0, expectedSHA: String? = nil) {
        dest = destination
        self.expectedSize = expectedSize
        self.expectedSHA = expectedSHA
        super.init()
        let cfg = URLSessionConfiguration.ephemeral
        cfg.timeoutIntervalForRequest = 20
        cfg.timeoutIntervalForResource = 300
        cfg.requestCachePolicy = .reloadIgnoringLocalCacheData
        session = URLSession(configuration: cfg, delegate: self, delegateQueue: .main)
    }

    func start(_ url: URL) {
        var req = URLRequest(url: url)
        // 让代理不要把前一次的错误页缓存下来
        req.setValue("no-cache", forHTTPHeaderField: "Cache-Control")
        req.setValue("AiChaCha", forHTTPHeaderField: "User-Agent")
        session.downloadTask(with: req).resume()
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

        let status = (downloadTask.response as? HTTPURLResponse)?.statusCode ?? -1
        let fm = FileManager.default
        let bytes = (try? fm.attributesOfItem(atPath: location.path)[.size] as? Int) ?? 0

        func reject(_ reason: String) {
            try? fm.removeItem(at: location)
            onFinish?(nil, reason)
            s.finishTasksAndInvalidate()
        }

        guard status == 200 else {
            reject("服务器返回 \(status)（\(bytes) 字节）")
            return
        }
        guard bytes > 1024 else {
            let body = (try? String(contentsOf: location, encoding: .utf8))?.prefix(60) ?? ""
            reject("下载内容异常，只有 \(bytes) 字节：\(body)")
            return
        }
        if expectedSize > 0, bytes != expectedSize {
            reject("大小不符：应为 \(expectedSize) 字节，实际 \(bytes) 字节")
            return
        }
        // ipa 就是 zip：必须以 PK 开头
        guard let head = try? FileHandle(forReadingFrom: location).readData(ofLength: 4),
              head.count == 4,
              head[head.startIndex] == 0x50, head[head.startIndex + 1] == 0x4B else {
            reject("下载内容不是安装包（\(bytes) 字节）")
            return
        }
        if let want = expectedSHA?.lowercased(), !want.isEmpty {
            let got = ReleaseDownloader.sha256(of: location)
            if got != want {
                reject("SHA-256 校验不通过")
                return
            }
        }

        do {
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

    private static func sha256(of url: URL) -> String {
        guard let h = try? FileHandle(forReadingFrom: url) else { return "" }
        defer { try? h.close() }
        var hasher = SHA256()
        while true {
            let d = h.readData(ofLength: 1 << 20)
            if d.isEmpty { break }
            hasher.update(data: d)
        }
        return hasher.finalize().map { String(format: "%02x", $0) }.joined()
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
    @Published var errorMessage: String?         // 下载/校验失败原因

    @Published private(set) var muted: Bool
    @Published private(set) var skippedVersion: String

    private var downloader: ReleaseDownloader?
    private var didAutoCheck = false
    private var autoWork: DispatchWorkItem?
    private var lastError = ""

    private enum K {
        static let muted = "acc.update.muted"
        static let skip = "acc.update.skipVersion"
        static let lastCheck = "acc.update.lastCheck"
        static let seen = "acc.update.seenVersion"
    }

    private init() {
        let d = UserDefaults.standard
        muted = d.bool(forKey: K.muted)
        skippedVersion = d.string(forKey: K.skip) ?? ""

        // 版本升级后重置「跳过此版本 / 不再提示」：新版本一定有新东西要提示
        let cur = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? ""
        let seen = d.string(forKey: K.seen) ?? ""
        if !cur.isEmpty && seen != cur {
            if !seen.isEmpty {                       // 是升级，不是首次安装
                muted = false
                skippedVersion = ""
                d.set(false, forKey: K.muted)
                d.removeObject(forKey: K.skip)
            }
            d.set(cur, forKey: K.seen)
        }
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
            // 只有在「自动检查」时才尊重跳过/静音；用户手动点检查更新必须给出弹窗
            if silent, muted || rel.version == skippedVersion { return }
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

        // version.json：{version, notes, asset, size, url, sha256}
        if let v = obj["version"] as? String {
            let asset = (obj["asset"] as? String) ?? "ACC-\(v)-native-unsigned.ipa"
            return AppRelease(version: v,
                              notes: (obj["notes"] as? String) ?? "",
                              assetName: asset,
                              size: (obj["size"] as? NSNumber)?.intValue ?? 0,
                              remoteURL: (obj["url"] as? String) ?? "",
                              sha256: obj["sha256"] as? String)
        }
        // GitHub API：{tag_name, body, assets:[{name,size,browser_download_url}]}
        if let tag = obj["tag_name"] as? String {
            let v = tag.replacingOccurrences(of: "v", with: "")
                .replacingOccurrences(of: "-native", with: "")
            let assets = obj["assets"] as? [[String: Any]] ?? []
            guard let a = assets.first(where: { ($0["name"] as? String)?.hasSuffix(".ipa") == true }),
                  let name = a["name"] as? String else { return nil }
            return AppRelease(version: v,
                              notes: (obj["body"] as? String) ?? "",
                              assetName: name,
                              size: (a["size"] as? NSNumber)?.intValue ?? 0,
                              remoteURL: (a["browser_download_url"] as? String) ?? "")
        }
        return nil
    }

    // MARK: 弹窗里的选择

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

    func dismissPrompt() {
        prompt = nil
        errorMessage = nil
    }

    // MARK: 下载

    func download() {
        guard let rel = prompt ?? release, progress == nil else { return }
        errorMessage = nil
        lastError = ""
        startDownload(rel, mirrorIndex: 0)
    }

    private func startDownload(_ rel: AppRelease, mirrorIndex: Int) {
        let urls = rel.mirrors
        guard mirrorIndex < urls.count else {
            progress = nil
            let detail = lastError.isEmpty ? "请检查网络后重试" : lastError
            errorMessage = "下载失败：\(detail)"
            message = "更新包下载失败"
            return
        }

        let dir = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("爱查查/更新", isDirectory: true)
        let dest = dir.appendingPathComponent(rel.assetName)

        progress = 0
        downloadedURL = nil
        let d = ReleaseDownloader(destination: dest, expectedSize: rel.size, expectedSHA: rel.sha256)
        downloader = d
        d.onProgress = { [weak self] p in
            Task { @MainActor in self?.progress = p }
        }
        d.onFinish = { [weak self] url, reason in
            Task { @MainActor in
                guard let self = self else { return }
                self.downloader = nil
                if let url = url {
                    self.progress = nil
                    self.downloadedURL = url
                    self.message = "已下载 v\(rel.version)"
                    self.errorMessage = nil
                    Haptics.success()
                } else {
                    self.lastError = reason ?? "未知错误"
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
        guard let url = downloadedURL else { return }
        let size = (try? FileManager.default.attributesOfItem(atPath: url.path)[.size] as? Int) ?? 0
        guard size > 1024, let data = try? Data(contentsOf: url), data.prefix(2) == Data([0x50, 0x4B]) else {
            errorMessage = "安装包不完整（\(size) 字节），已丢弃，请重新下载"
            downloadedURL = nil
            try? FileManager.default.removeItem(at: url)
            return
        }
        WebController.shared.shareData(data, name: url.lastPathComponent)
    }
}

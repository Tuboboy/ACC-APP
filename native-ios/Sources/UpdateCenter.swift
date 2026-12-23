import Combine
import CryptoKit
import Foundation
#if os(macOS)
import AppKit
#endif
import SwiftUI

// MARK: - 安装形态

extension UpdateCenter {
    /// 巨魔版没有 embedded.mobileprovision；自签 / 侧载签名一定带描述文件。
    static var runningTrollStore: Bool {
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("-fakeTroll") { return true }
        if ProcessInfo.processInfo.arguments.contains("-fakeSigned") { return false }
        #endif
        return !FileManager.default.fileExists(
            atPath: Bundle.main.bundlePath + "/embedded.mobileprovision")
    }
}

// MARK: - 远端版本信息

struct AppRelease: Identifiable, Equatable {
    let version: String
    /// 构建号（GitHub 标签 `-ios.21` / 旧标签 `-native.20`，或 version.json 的 build）
    let build: Int
    let notes: String
    let assetName: String
    let size: Int
    /// 发布页上的原始下载地址（GitHub 给的 browser_download_url 优先，拿不到才按规则拼）
    let remoteURL: String
    /// 可选：清单里声明的 SHA-256
    let sha256: String?
    /// 显示用构建名（25 / 25-1 / 25-2…）：version.json 的 buildName，或标题里的 build 25-1
    let buildName: String?

    /// 版本号相同、build 不同也算不同版本，跳过时按它区分
    var id: String { build > 0 ? version + "#" + String(build) : version }

    var displayVersion: String {
        if let n = buildName, !n.isEmpty { return "v\(version)（build \(n)）" }
        return build > 0 ? "v\(version)（build \(build)）" : "v\(version)"
    }

    init(version: String, build: Int = 0, notes: String, assetName: String, size: Int,
         remoteURL: String = "", sha256: String? = nil, buildName: String? = nil) {
        self.version = version
        self.build = build
        self.notes = notes
        self.assetName = assetName
        self.size = size
        self.remoteURL = remoteURL
        self.sha256 = sha256
        self.buildName = buildName
    }

    /// 原始 GitHub 直链：优先用发布接口给出的地址，避免自己拼错版本号/文件名
    var directURL: URL? {
        if !remoteURL.isEmpty, let u = URL(string: remoteURL) { return u }
        let tag = build > 0 ? "v\(version)-ios.\(build)" : "v\(version)-ios"
        return URL(string: "https://github.com/Tuboboy/ACC-APP/releases/download/\(tag)/\(assetName)")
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

    /// 当前这条更新指向巨魔包吗
    var isTrollPackage: Bool { assetName.lowercased().hasSuffix(".tipa") }

    /// 当前这条更新指向 macOS 的 dmg 吗
    var isMacPackage: Bool { assetName.lowercased().hasSuffix(".dmg") }

    /// 下载落盘名：iOS 统一 `ACC-<版本>(build <构建号>)-ios-unsigned.ipa`，macOS `ACC-<版本>-build<显示名>-mac.dmg`
    var saveName: String {
        let shown = (buildName?.isEmpty == false) ? buildName! : (build > 0 ? String(build) : "")
        if isMacPackage {
            let tail = shown.isEmpty ? String(build) : shown
            return "ACC-\(version)-build\(tail)-mac.dmg"
        }
        let tag = shown.isEmpty ? "ACC-\(version)-ios" : "ACC-\(version)(build \(shown))-ios"
        return assetName.lowercased().hasSuffix(".tipa") ? tag + "-trollstore.tipa" : tag + "-unsigned.ipa"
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

    /// 安装包形态：ipa/tipa 是 zip（PK 开头），dmg 末尾有 koly 块
    enum Kind { case zip, dmg }
    private var kind: Kind = .zip

    init(destination: URL, expectedSize: Int = 0, expectedSHA: String? = nil, kind: Kind = .zip) {
        dest = destination
        self.expectedSize = expectedSize
        self.expectedSHA = expectedSHA
        self.kind = kind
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
        // ipa 是 zip（PK 开头）；dmg 尾部有 512 字节的 koly 块
        switch kind {
        case .zip:
            guard let head = try? FileHandle(forReadingFrom: location).readData(ofLength: 4),
                  head.count == 4,
                  head[head.startIndex] == 0x50, head[head.startIndex + 1] == 0x4B else {
                reject("下载内容不是安装包（\(bytes) 字节）")
                return
            }
        case .dmg:
            guard let h = try? FileHandle(forReadingFrom: location) else {
                reject("更新包读取失败（\(bytes) 字节）")
                return
            }
            let total = (try? h.seekToEnd()) ?? 0
            if total > 2048 { try? h.seek(toOffset: total - 2048) }
            let probe = (try? h.readDataToEndOfFile()) ?? Data()
            try? h.close()
            guard probe.range(of: Data("koly".utf8)) != nil else {
                reject("下载内容不是磁盘映像（\(bytes) 字节）")
                return
            }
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
    /// DEBUG 下可用环境变量 ACC_UPDATE_FEED 指定一个自建清单地址，方便本地验证更新链路
    private static let sources: [URL] = {
        var list: [URL] = [
            URL(string: "https://api.github.com/repos/Tuboboy/ACC-APP/releases/latest")!,
            URL(string: "https://cdn.jsdelivr.net/gh/Tuboboy/ACC-APP@main/native-ios/version.json")!,
            URL(string: "https://gh-proxy.com/https://raw.githubusercontent.com/Tuboboy/ACC-APP/main/native-ios/version.json")!
        ]
        #if DEBUG
        if let custom = ProcessInfo.processInfo.environment["ACC_UPDATE_FEED"],
           let u = URL(string: custom) {
            list.insert(u, at: 0)
        }
        #endif
        return list
    }()

    @Published var checking = false
    @Published var release: AppRelease?          // 远端最新
    @Published var prompt: AppRelease?           // 正在弹窗提示的版本
    @Published var progress: Double?             // 下载进度 0...1
    @Published var downloadedURL: URL?
    @Published var message: String?              // 设置页展示的检查结果
    @Published var errorMessage: String?         // 下载/校验失败原因
    #if os(macOS)
    @Published var installing = false            // 正在挂载 / 替换 App
    @Published var installNote: String?          // 安装阶段文案
    #endif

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
        let curShort = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? ""
        let curBuild = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "0"
        let cur = curShort + "(" + curBuild + ")"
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

    /// 纯整数构建号（ACCBuildNumber）：CFBundleVersion 现在写的是 25-2 这种显示名，
    /// 不能再拿来比大小，更新比较统一读这一份
    var currentBuild: String {
        if let n = Bundle.main.infoDictionary?["ACCBuildNumber"] as? String, !n.isEmpty { return n }
        return Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "0"
    }

    /// 显示用构建名：25 / 25-1 / 25-2…（由打包脚本写进 Info.plist 的 ACCBuildName）。
    /// 构建号本身必须保持纯整数，更新比较与安装覆盖都靠它。
    var currentBuildName: String {
        let n = Bundle.main.infoDictionary?["ACCBuildName"] as? String ?? ""
        return n.isEmpty ? currentBuild : n
    }

    var hasUpdate: Bool {
        guard let rel = release else { return false }
        return isUpdateAvailable(rel)
    }

    /// 版本号更高，或版本号相同但构建号更大，才算有更新
    func isUpdateAvailable(_ rel: AppRelease) -> Bool {
        if UpdateCenter.sameVersion(rel.version, currentVersion) {
            return rel.build > (Int(currentBuild) ?? 0)
        }
        return UpdateCenter.isNewer(rel.version, than: currentVersion)
    }

    static func sameVersion(_ a: String, _ b: String) -> Bool {
        !isNewer(a, than: b) && !isNewer(b, than: a)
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
        #if DEBUG
        print("[update] local=\(currentVersion)(\(currentBuild)) remote=\(rel.version)(\(rel.build)) newer=\(isUpdateAvailable(rel)) troll=\(UpdateCenter.runningTrollStore) asset=\(rel.assetName)")
        #endif
        if isUpdateAvailable(rel) {
            message = "发现新版本 " + rel.displayVersion
            // 只有在「自动检查」时才尊重跳过/静音；用户手动点检查更新必须给出弹窗
            if silent, muted || rel.id == skippedVersion { return }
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

        // version.json：{version, notes, asset, size, url, sha256, mac:{...}}
        // macOS 读 mac 块（dmg），iOS 读顶层（ipa/tipa）
        #if os(macOS)
        if let m = obj["mac"] as? [String: Any], let mv = m["version"] as? String {
            let mb: Int
            if let n = m["build"] as? NSNumber { mb = n.intValue }
            else if let t = m["build"] as? String { mb = Int(t) ?? 0 }
            else { mb = 0 }
            let name = (m["buildName"] as? String).flatMap { $0.isEmpty ? nil : (m["buildName"] as? String) }
            if let asset = m["asset"] as? String, !asset.isEmpty {
                return AppRelease(version: mv,
                                  build: mb,
                                  notes: (m["notes"] as? String) ?? (obj["notes"] as? String) ?? "",
                                  assetName: asset,
                                  size: (m["size"] as? NSNumber)?.intValue ?? 0,
                                  remoteURL: (m["url"] as? String) ?? "",
                                  sha256: m["sha256"] as? String,
                                  buildName: name)
            }
        }
        #endif
        if let v = obj["version"] as? String {
            let b: Int
            if let n = obj["build"] as? NSNumber { b = n.intValue }
            else if let t = obj["build"] as? String { b = Int(t) ?? 0 }
            else { b = 0 }
            let bName = (obj["buildName"] as? String).flatMap { $0.isEmpty ? nil : $0 }
            let tipa = obj["tipa"] as? [String: Any]
            if UpdateCenter.runningTrollStore, let t = tipa {
                return AppRelease(version: v,
                                  build: b,
                                  notes: (obj["notes"] as? String) ?? "",
                                  assetName: (t["asset"] as? String) ?? "ACC-\(v)(build \(b))-ios-trollstore.tipa",
                                  size: (t["size"] as? NSNumber)?.intValue ?? 0,
                                  remoteURL: (t["url"] as? String) ?? "",
                                  sha256: t["sha256"] as? String,
                                  buildName: bName)
            }
            let asset = (obj["asset"] as? String) ?? "ACC-\(v)(build \(b))-ios-unsigned.ipa"
            return AppRelease(version: v,
                              build: b,
                              notes: (obj["notes"] as? String) ?? "",
                              assetName: asset,
                              size: (obj["size"] as? NSNumber)?.intValue ?? 0,
                              remoteURL: (obj["url"] as? String) ?? "",
                              sha256: obj["sha256"] as? String,
                              buildName: bName)
        }
        // GitHub API：{tag_name, body, assets:[{name,size,browser_download_url}]}
        if let tag = obj["tag_name"] as? String {
            let parsed = UpdateCenter.parseTag(tag, name: obj["name"] as? String)
            let v = parsed.version
            let assets = obj["assets"] as? [[String: Any]] ?? []
            let ipa = assets.first { ($0["name"] as? String)?.lowercased().hasSuffix(".ipa") == true }
            let tipa = assets.first { ($0["name"] as? String)?.lowercased().hasSuffix(".tipa") == true }
            let dmg = assets.first { ($0["name"] as? String)?.lowercased().hasSuffix(".dmg") == true }
            #if os(macOS)
            let picked = dmg
            #else
            let picked = UpdateCenter.runningTrollStore ? (tipa ?? ipa) : (ipa ?? tipa)
            #endif
            guard let a = picked, let name = a["name"] as? String else { return nil }
            return AppRelease(version: v,
                              build: parsed.build,
                              notes: (obj["body"] as? String) ?? "",
                              assetName: name,
                              size: (a["size"] as? NSNumber)?.intValue ?? 0,
                              remoteURL: (a["browser_download_url"] as? String) ?? "",
                              buildName: UpdateCenter.titleBuildName(obj["name"] as? String))
        }
        return nil
    }

    /// 从发布页标题里取显示名：`ACC-1.0.0（build 25-1）` → `25-1`
    static func titleBuildName(_ title: String?) -> String? {
        guard let t = title, !t.isEmpty else { return nil }
        let pat = #"build\s*([0-9]+(?:-[0-9]+)?)"#
        guard let re = try? NSRegularExpression(pattern: pat, options: [.caseInsensitive]),
              let m = re.firstMatch(in: t, range: NSRange(t.startIndex..., in: t)) else { return nil }
        let ns = t as NSString
        return ns.substring(with: m.range(at: 1))
    }

    /// 解析发布标签：`v1.0.0-ios`（首版，build 0）→ 1.0.0 / 0；
    /// `v1.0.0-ios.21` → 1.0.0 / 21；兼容旧标签 `v1.0.0-native` / `v1.0.0-native.20`。
    /// 标签里没有 build 时再看标题里的“build N”。
    static func parseTag(_ tag: String, name: String?) -> (version: String, build: Int) {
        var raw = tag
        if raw.hasPrefix("v") { raw.removeFirst() }
        var version = raw
        var build = 0
        let pat = #"^([0-9]+(?:\.[0-9]+)*)-(?:ios|native)(?:\.([0-9]+))?$"#
        if let re = try? NSRegularExpression(pattern: pat),
           let m = re.firstMatch(in: raw, range: NSRange(raw.startIndex..., in: raw)) {
            let ns = raw as NSString
            version = ns.substring(with: m.range(at: 1))
            if m.range(at: 2).location != NSNotFound {
                build = Int(ns.substring(with: m.range(at: 2))) ?? 0
            }
        } else if let r = raw.range(of: "-ios") ?? raw.range(of: "-native") {
            version = String(raw[..<r.lowerBound])
        }
        if build == 0, let name = name,
           let re = try? NSRegularExpression(pattern: #"build\s*([0-9]+)"#),
           let m = re.firstMatch(in: name, range: NSRange(name.startIndex..., in: name)) {
            build = Int((name as NSString).substring(with: m.range(at: 1))) ?? 0
        }
        return (version, build)
    }

    // MARK: 弹窗里的选择

    func skipThisVersion() {
        if let rel = prompt {
            skippedVersion = rel.id
            UserDefaults.standard.set(rel.id, forKey: K.skip)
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

        #if os(macOS)
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("ACCUpdate", isDirectory: true)
        #else
        let dir = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("爱查查/更新", isDirectory: true)
        #endif
        let dest = dir.appendingPathComponent(rel.saveName)

        progress = 0
        downloadedURL = nil
        let d = ReleaseDownloader(destination: dest, expectedSize: rel.size, expectedSHA: rel.sha256,
                                  kind: rel.isMacPackage ? .dmg : .zip)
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
                    self.message = "已下载 " + rel.displayVersion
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

// MARK: - macOS 就地更新（下载 dmg → 挂载 → 替换 App → 重启）

#if os(macOS)
extension UpdateCenter {
    /// 下载完成后一键安装：挂载 dmg、用新包替换当前 App、自动重启
    func installDownloaded() {
        guard let dmg = downloadedURL, !installing else { return }
        installing = true
        installNote = "正在挂载更新包…"
        errorMessage = nil

        let fm = FileManager.default
        let target = Bundle.main.bundleURL.standardizedFileURL
        let mount = fm.temporaryDirectory.appendingPathComponent("ACCUpdateMount-\(UUID().uuidString)")
        try? fm.createDirectory(at: mount, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: mount) }

        guard runTool("/usr/bin/hdiutil", ["attach", "-nobrowse", "-quiet", "-mountpoint", mount.path, dmg.path]) == 0 else {
            installFailed("更新包挂载失败", dmg: dmg)
            return
        }
        let apps = ((try? fm.contentsOfDirectory(at: mount, includingPropertiesForKeys: nil)) ?? [])
            .filter { $0.pathExtension == "app" }
        guard let newApp = apps.first else {
            _ = runTool("/usr/bin/hdiutil", ["detach", "-quiet", mount.path])
            installFailed("更新包里没有找到 App", dmg: dmg)
            return
        }

        installNote = "正在复制新版本…"
        let stage = fm.temporaryDirectory.appendingPathComponent("ACCUpdateStage-\(UUID().uuidString)")
        try? fm.createDirectory(at: stage, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: stage) }
        let staged = stage.appendingPathComponent(target.lastPathComponent)
        guard runTool("/usr/bin/ditto", [newApp.path, staged.path]) == 0 else {
            _ = runTool("/usr/bin/hdiutil", ["detach", "-quiet", mount.path])
            installFailed("复制新版本失败", dmg: dmg)
            return
        }
        _ = runTool("/usr/bin/hdiutil", ["detach", "-quiet", mount.path])

        installNote = "正在安装并重启…"
        let old = target.deletingLastPathComponent()
            .appendingPathComponent(target.lastPathComponent + ".old")
        try? fm.removeItem(at: old)
        // 运行中的 .app 可以先改名腾位置，再把新包放进来
        var movedOld = false
        if (try? fm.moveItem(at: target, to: old)) != nil {
            movedOld = true
        } else {
            try? fm.removeItem(at: target)
        }
        var ok = (try? fm.moveItem(at: staged, to: target)) != nil
        if !ok { ok = runTool("/usr/bin/ditto", [staged.path, target.path]) == 0 }
        guard ok else {
            if movedOld { try? fm.moveItem(at: old, to: target) }
            installFailed("替换应用失败（可能没有写入权限）", dmg: dmg)
            return
        }

        _ = runTool("/usr/bin/xattr", ["-cr", target.path])
        _ = runTool("/usr/bin/codesign", ["--force", "--deep", "-s", "-", target.path])
        try? fm.removeItem(at: old)
        try? fm.removeItem(at: dmg)

        downloadedURL = nil
        installNote = "已更新，正在重启…"
        Haptics.success()

        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/open")
        p.arguments = ["-n", target.path]
        try? p.run()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) {
            NSApp.terminate(nil)
        }
    }

    /// 装不上时把 dmg 交给访达，用户拖进「应用程序」也能完成更新
    private func installFailed(_ reason: String, dmg: URL) {
        installing = false
        installNote = nil
        errorMessage = reason + "。已用访达打开更新包，把「爱查查」拖进「应用程序」即可完成更新。"
        message = "更新安装失败"
        NSWorkspace.shared.activateFileViewerSelecting([dmg])
    }

    @discardableResult
    private func runTool(_ path: String, _ args: [String]) -> Int32 {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: path)
        p.arguments = args
        p.standardOutput = FileHandle.nullDevice
        p.standardError = FileHandle.nullDevice
        do { try p.run() } catch { return -1 }
        p.waitUntilExit()
        return p.terminationStatus
    }
}
#endif

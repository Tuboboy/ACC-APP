import SwiftUI
#if canImport(UIKit)
import UIKit
import Photos
#endif

// MARK: - 二维码取图（内存 + 磁盘缓存、登录后预取、长按保存）
//
// 老实现用 AsyncImage 直接打 /api/qr/file，每次进弹层都要等一次完整网络往返
// （首次尤其慢），切微信/QQ 也只是换 URL 再等一遍，弱网时还会停在转圈上。
// 这里改成：进弹层就把 wx/qq 两张一起预取 → 内存 Map 命中即出图，
// 同时落一份到 Caches/QR，下次冷启动也秒开；长按 iOS 存「相册」、Mac 存「下载」。

#if canImport(UIKit)
typealias QrBitmap = UIImage
#else
typealias QrBitmap = NSImage
#endif

@MainActor
final class QrCache: ObservableObject {
    static let shared = QrCache()

    @Published private(set) var images: [String: QrBitmap] = [:]
    @Published private(set) var failed: Set<String> = []

    private var loading: Set<String> = []
    private let dir: URL
    private let stampKey = "acc.qr.stamp."

    init() {
        let base = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
        dir = base.appendingPathComponent("QR", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        loadDisk()
    }

    private func file(_ k: String) -> URL { dir.appendingPathComponent("qr_\(k).png") }

    private func loadDisk() {
        for k in ["wx", "qq"] {
            guard let d = try? Data(contentsOf: file(k)), let img = QrBitmap(data: d) else { continue }
            images[k] = img
        }
    }

    func image(_ k: String) -> QrBitmap? { images[k] }

    private func stamp(_ k: String) -> Date {
        let t = UserDefaults.standard.double(forKey: stampKey + k)
        return t > 0 ? Date(timeIntervalSince1970: t) : .distantPast
    }

    /// 站点地址兜底：调试/未探测到线路时也照样能取图（/api/qr/file 不需要登录）
    private func resolved(_ base: String) -> String {
        base.isEmpty ? "https://acc.240513.xyz" : base
    }

    /// 进弹层就调：缓存够新就直接用，否则后台刷新（有旧图先显示旧图，不挡用户）
    func prefetch(base: String, keys: [String] = ["wx", "qq"]) {
        let base = resolved(base)
        for k in keys {
            if images[k] != nil, Date().timeIntervalSince(stamp(k)) < 6 * 3600 { continue }
            fetch(base: base, key: k)
        }
    }

    func fetch(base: String, key: String) {
        guard !loading.contains(key) else { return }
        let base = resolved(base)
        guard let url = URL(string: base + "/api/qr/file?k=" + key) else { return }
        loading.insert(key)
        var req = URLRequest(url: url)
        req.timeoutInterval = 12
        req.cachePolicy = .reloadIgnoringLocalCacheData   // 缓存自己管，别让 URLCache 乱回旧图
        URLSession.shared.dataTask(with: req) { [weak self] data, resp, _ in
            Task { @MainActor in
                guard let self else { return }
                self.loading.remove(key)
                let code = (resp as? HTTPURLResponse)?.statusCode ?? 0
                if code == 200, let d = data, let img = QrBitmap(data: d) {
                    self.images[key] = img
                    self.failed.remove(key)
                    UserDefaults.standard.set(Date().timeIntervalSince1970, forKey: self.stampKey + key)
                    try? d.write(to: self.file(key))
                } else if self.images[key] == nil {
                    self.failed.insert(key)
                }
            }
        }.resume()
    }
}

/// 二维码图（联系作者 / 联系管理员共用）：一张方卡 + 图，长按保存
struct QrImageView: View {
    let base: String
    let key: String
    var side: CGFloat = 250
    var imageSide: CGFloat = 226
    var emptyText: String = "暂未上传该二维码"

    @ObservedObject private var cache = QrCache.shared
    @State private var tip: String?

    private var cardFill: Color {
        #if canImport(UIKit)
        return Color(uiColor: .secondarySystemGroupedBackground)
        #else
        return Color(nsColor: .controlBackgroundColor)
        #endif
    }

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .fill(cardFill)
                .frame(width: side, height: side)

            if let img = cache.image(key) {
                Group {
                    #if canImport(UIKit)
                    Image(uiImage: img)
                        .resizable()
                    #else
                    Image(nsImage: img)
                        .resizable()
                    #endif
                }
                .scaledToFit()
                .frame(width: imageSide, height: imageSide)
                .contentShape(Rectangle())
                .onLongPressGesture(minimumDuration: 0.35) { save(img) }
            } else if cache.failed.contains(key) {
                VStack(spacing: 8) {
                    Text(emptyText)
                        .font(.system(size: 13))
                        .foregroundStyle(.secondary)
                    Button("重试") { cache.fetch(base: base, key: key) }
                        .font(.system(size: 12, weight: .medium))
                        .buttonStyle(.plain)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 5)
                        .background(Color.accentColor.opacity(0.12), in: Capsule())
                }
            } else {
                ProgressView()
            }

            if let t = tip {
                Text(t)
                    .font(.system(size: 11.5))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(Color.black.opacity(0.78), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                    .transition(.opacity)
            }
        }
        .animation(.easeInOut(duration: 0.18), value: tip)
        .onAppear { cache.prefetch(base: base) }
    }

    private func flash(_ s: String) {
        tip = s
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.6) {
            if tip == s { tip = nil }
        }
    }

    private func save(_ img: QrBitmap) {
        #if canImport(UIKit)
        let write = {
            PHPhotoLibrary.shared().performChanges({
                PHAssetChangeRequest.creationRequestForAsset(from: img)
            }) { ok, _ in
                DispatchQueue.main.async {
                    if ok { Haptics.light(); flash("已存相册") }
                    else { flash("保存失败，请重试") }
                }
            }
        }
        switch PHPhotoLibrary.authorizationStatus(for: .addOnly) {
        case .authorized, .limited:
            write()
        case .notDetermined:
            PHPhotoLibrary.requestAuthorization(for: .addOnly) { st in
                DispatchQueue.main.async {
                    if st == .authorized || st == .limited { write() }
                    else { flash("没有相册权限，去设置里打开") }
                }
            }
        default:
            flash("没有相册权限，去设置里打开")
        }
        #else
        // Mac：没有相册概念，落到「下载」
        guard let tiff = img.tiffRepresentation,
              let rep = NSBitmapImageRep(data: tiff),
              let png = rep.representation(using: .png, properties: [:]) else {
            flash("保存失败，请重试")
            return
        }
        let dir = FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask)[0]
        let name = (key == "qq" ? "联系作者-QQ二维码" : "联系作者-微信二维码") + ".png"
        var url = dir.appendingPathComponent(name)
        if FileManager.default.fileExists(atPath: url.path) {
            url = dir.appendingPathComponent("联系作者-\(key)-\(Int(Date().timeIntervalSince1970)).png")
        }
        do {
            try png.write(to: url)
            Haptics.light()
            flash("已存到下载")
        } catch {
            flash("保存失败，请重试")
        }
        #endif
    }
}

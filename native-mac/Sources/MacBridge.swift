import SwiftUI
import AppKit
import WebKit
import UniformTypeIdentifiers

// MARK: - 原生壳与站点之间的桥（隐藏 WKWebView，负责记录、原件、导出落盘）

enum Haptics {
    static func light() { NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now) }
    static func medium() { NSHapticFeedbackManager.defaultPerformer.perform(.generic, performanceTime: .now) }
    static func success() { NSHapticFeedbackManager.defaultPerformer.perform(.levelChange, performanceTime: .now) }
    static func select() { NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now) }
}

enum MacFileTypes {
    static let xls: [UTType] = {
        var out: [UTType] = []
        for ext in ["xlsx", "xlsm", "xls"] {
            if let t = UTType(filenameExtension: ext) { out.append(t) }
        }
        out.append(.data)
        return out
    }()
}

final class WebController: NSObject, ObservableObject {
    static let shared = WebController()

    @Published var loaded = false

    private var web: WKWebView?
    private var pending: [(String, [String: Any], (Any?) -> Void)] = []
    private var booting = false

    func boot() {
        if web != nil || booting { return }
        booting = true
        let cfg = WKWebViewConfiguration()
        cfg.websiteDataStore = .default()
        cfg.defaultWebpagePreferences.allowsContentJavaScript = true
        let w = WKWebView(frame: NSRect(x: 0, y: 0, width: 1024, height: 720), configuration: cfg)
        w.customUserAgent = "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) "
            + "AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.0 Safari/605.1.15"
        w.navigationDelegate = self
        web = w
        let base = MacNet.shared.base
        if let u = URL(string: base + "/acc.html") {
            w.load(URLRequest(url: u))
        }
    }

    /// 执行一段 JS（可 await Promise），拿回可 JSON 化的结果
    func jsAsync(_ code: String, args: [String: Any] = [:], completion: @escaping (Any?) -> Void) {
        if !loaded {
            pending.append((code, args, completion))
            boot()
            return
        }
        run(code, args, completion)
    }

    private func run(_ code: String, _ args: [String: Any], _ completion: @escaping (Any?) -> Void) {
        guard let w = web else {
            completion(nil)
            return
        }
        w.callAsyncJavaScript(code, arguments: args, in: nil, in: .page) { result in
            DispatchQueue.main.async {
                switch result {
                case .success(let v):
                    completion(v)
                case .failure(let e):
                    completion(["ok": false, "msg": e.localizedDescription])
                }
            }
        }
    }

    private func flush() {
        let list = pending
        pending.removeAll()
        for (code, args, done) in list {
            run(code, args, done)
        }
    }

    /// 导出/分享落盘：走系统保存面板，返回是否保存成功
    func shareData(_ data: Data, name: String, completion: @escaping (Bool) -> Void) {
        DispatchQueue.main.async {
            let panel = NSSavePanel()
            panel.nameFieldStringValue = name
            panel.canCreateDirectories = true
            panel.isExtensionHidden = false
            if let ext = name.split(separator: ".").last, !ext.isEmpty {
                panel.allowedContentTypes = []
            }
            panel.begin { resp in
                guard resp == .OK, let url = panel.url else {
                    completion(false)
                    return
                }
                do {
                    try data.write(to: url, options: .atomic)
                    NSWorkspace.shared.activateFileViewerSelecting([url])
                    completion(true)
                } catch {
                    completion(false)
                }
            }
        }
    }
}

extension WebController: WKNavigationDelegate {
    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        loaded = true
        flush()
    }

    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        loaded = false
    }

    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        loaded = false
        // 线路不通时换一条再试一次
        MacNet.shared.probeAll { [weak self] in
            guard let self = self, let w = self.web else { return }
            if let u = URL(string: MacNet.shared.base + "/acc.html") {
                w.load(URLRequest(url: u))
            }
        }
    }
}

// MARK: - 文件选择（NSOpenPanel，替代 iOS 的 UIDocumentPicker）

struct FilePicker: View {
    let types: [UTType]
    let allowsMultiple: Bool
    let onPick: ([URL]) -> Void
    let onCancel: () -> Void

    @State private var opened = false

    var body: some View {
        VStack(spacing: 10) {
            ProgressView()
            Text("正在打开文件选择器…").font(.system(size: 12)).foregroundStyle(.secondary)
        }
        .frame(width: 240, height: 120)
        .onAppear {
            guard !opened else { return }
            opened = true
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) {
                let panel = NSOpenPanel()
                panel.allowsMultipleSelection = allowsMultiple
                panel.canChooseDirectories = false
                panel.canChooseFiles = true
                panel.allowedContentTypes = types
                panel.begin { resp in
                    if resp == .OK {
                        onPick(panel.urls)
                    } else {
                        onCancel()
                    }
                }
            }
        }
    }
}

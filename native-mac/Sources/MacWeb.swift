import SwiftUI
import WebKit
import AppKit

// MARK: - 网页内核（承载网页版全部功能）

final class WebBox: NSObject, ObservableObject {
    static let shared = WebBox()

    @Published var canBack = false
    @Published var canForward = false
    @Published var loading = false
    @Published var pageTitle = "爱查查"
    @Published var urlText = ""

    let web: WKWebView

    override init() {
        let cfg = WKWebViewConfiguration()
        cfg.websiteDataStore = .default()
        cfg.defaultWebpagePreferences.allowsContentJavaScript = true
        cfg.preferences.javaScriptCanOpenWindowsAutomatically = true
        web = WKWebView(frame: .zero, configuration: cfg)
        super.init()
        web.customUserAgent = "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) "
            + "AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.0 Safari/605.1.15"
        web.navigationDelegate = self
        web.allowsBackForwardNavigationGestures = true
    }

    func load(_ target: String) {
        guard let u = URL(string: target) else { return }
        web.load(URLRequest(url: u))
    }

    func reload() { web.reload() }
    func back() { if web.canGoBack { web.goBack() } }
    func forward() { if web.canGoForward { web.goForward() } }

    fileprivate func sync() {
        canBack = web.canGoBack
        canForward = web.canGoForward
        urlText = web.url?.absoluteString ?? ""
        if let t = web.title, !t.isEmpty { pageTitle = t }
    }
}

extension WebBox: WKNavigationDelegate {
    func webView(_ webView: WKWebView, didStartProvisionalNavigation navigation: WKNavigation!) {
        loading = true
        sync()
    }

    func webView(_ webView: WKWebView, didCommit navigation: WKNavigation!) {
        sync()
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        loading = false
        sync()
    }

    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        loading = false
        sync()
    }

    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        loading = false
        sync()
    }

    func webView(_ webView: WKWebView,
                 decidePolicyFor navigationAction: WKNavigationAction,
                 decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
        guard let u = navigationAction.request.url else {
            decisionHandler(.allow)
            return
        }
        let scheme = (u.scheme ?? "").lowercased()
        if !["http", "https", "about", "blob", "data", "file"].contains(scheme) {
            NSWorkspace.shared.open(u)
            decisionHandler(.cancel)
            return
        }
        // 站外链接一律交给系统浏览器，避免把内核困在第三方页面
        if navigationAction.navigationType == .linkActivated,
           navigationAction.targetFrame == nil,
           let host = u.host ?? "",
           !host.contains("240513") {
            NSWorkspace.shared.open(u)
            decisionHandler(.cancel)
            return
        }
        decisionHandler(.allow)
    }

    func webView(_ webView: WKWebView,
                 navigationAction: WKNavigationAction,
                 didBecome download: WKDownload) {
        download.delegate = DownloadSink.shared
    }

    func webView(_ webView: WKWebView,
                 navigationResponse: WKNavigationResponse,
                 didBecome download: WKDownload) {
        download.delegate = DownloadSink.shared
    }
}

// MARK: - 下载落地（网页里点导出、下载原件都走这里，存到「下载」）

final class DownloadSink: NSObject, WKDownloadDelegate {
    static let shared = DownloadSink()

    private var dest: [ObjectIdentifier: URL] = [:]

    func download(_ download: WKDownload,
                  decideDestinationUsing response: URLResponse,
                  suggestedFilename: String,
                  completionHandler: @escaping (URL?) -> Void) {
        let fm = FileManager.default
        let dir = fm.urls(for: .downloadsDirectory, in: .userDomainMask)[0]
        var name = suggestedFilename.isEmpty ? "下载文件" : suggestedFilename
        name = name.replacingOccurrences(of: "/", with: "_")
        var url = dir.appendingPathComponent(name)
        let base = url.deletingPathExtension().lastPathComponent
        let ext = url.pathExtension
        var i = 2
        while fm.fileExists(atPath: url.path) {
            let n = base + "-" + String(i) + (ext.isEmpty ? "" : "." + ext)
            url = dir.appendingPathComponent(n)
            i += 1
        }
        dest[ObjectIdentifier(download)] = url
        completionHandler(url)
    }

    func downloadDidFinish(_ download: WKDownload) {
        guard let url = dest[ObjectIdentifier(download)] else { return }
        dest[ObjectIdentifier(download)] = nil
        NSWorkspace.shared.activateFileViewerSelecting([url])
    }

    func download(_ download: WKDownload, didFailWithError error: Error, resumeData: Data?) {
        dest[ObjectIdentifier(download)] = nil
    }
}

// MARK: - SwiftUI 承载

struct MacWebView: NSViewRepresentable {
    @ObservedObject var box: WebBox

    func makeNSView(context: Context) -> WKWebView {
        box.web
    }

    func updateNSView(_ nsView: WKWebView, context: Context) {}
}

struct WebPane: View {
    @ObservedObject var net: MacNet
    @ObservedObject var web: WebBox

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                if web.loading {
                    ProgressView().scaleEffect(0.6).frame(width: 16)
                } else {
                    Circle()
                        .fill(Color.green.opacity(0.85))
                        .frame(width: 7, height: 7)
                }
                Text(web.pageTitle)
                    .font(.system(size: 11, weight: .medium))
                    .lineLimit(1)
                Text(web.urlText)
                    .font(.system(size: 10))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                Spacer(minLength: 0)
                Text(net.labelOf(net.base) + (net.hasIPv6 ? " · IPv6" : ""))
                    .font(.system(size: 10))
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 5)
            .background(Color(nsColor: .windowBackgroundColor))

            Divider()

            MacWebView(box: web)
        }
        .background(Color(nsColor: .textBackgroundColor))
    }
}

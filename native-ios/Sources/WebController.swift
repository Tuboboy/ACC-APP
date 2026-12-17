import Foundation
import UIKit
import WebKit

/// 承载站点的 WebView。整个 App 只创建一份，两个 Tab 共用，保证登录态与滚动位置不丢
final class WebController: NSObject, ObservableObject {

    static let shared = WebController()

    /// 页面落点：主页 / 登录页 / 其他（公告等）
    enum PageKind { case app, login, other }

    /// 页面加载完成后回调落点，AppModel 据此决定显示原生登录页还是业务界面
    var onPageKind: ((PageKind) -> Void)?

    @Published var loaded = false
    @Published var progress: Double = 0
    @Published var currentHost: String = ""
    @Published var lastError: String?

    let webView: WKWebView
    private var currentBase: String?

    override init() {
        let cfg = WKWebViewConfiguration()
        cfg.allowsInlineMediaPlayback = true
        cfg.defaultWebpagePreferences.allowsContentJavaScript = true
        cfg.websiteDataStore = .default()
        cfg.applicationNameForUserAgent = "AiChaCha/3.0"

        let ucc = WKUserContentController()
        ucc.addUserScript(WKUserScript(source: Bridge.documentStart,
                                      injectionTime: .atDocumentStart,
                                      forMainFrameOnly: true))
        ucc.addUserScript(WKUserScript(source: Bridge.documentEnd,
                                      injectionTime: .atDocumentEnd,
                                      forMainFrameOnly: true))
        cfg.userContentController = ucc

        webView = WKWebView(frame: .zero, configuration: cfg)
        super.init()

        ucc.add(self, name: "accNative")
        webView.navigationDelegate = self
        webView.uiDelegate = self
        webView.allowsBackForwardNavigationGestures = true
        webView.allowsLinkPreview = true
        webView.isOpaque = false
        webView.backgroundColor = .systemBackground
        webView.scrollView.backgroundColor = .systemBackground
        webView.scrollView.contentInsetAdjustmentBehavior = .automatic
        if #available(iOS 16.4, *) { webView.isInspectable = true }

        webView.addObserver(self, forKeyPath: #keyPath(WKWebView.estimatedProgress), options: [.new], context: nil)

        let rc = UIRefreshControl()
        rc.tintColor = .secondaryLabel
        rc.addTarget(self, action: #selector(onRefresh), for: .valueChanged)
        webView.scrollView.refreshControl = rc
    }

    deinit {
        webView.removeObserver(self, forKeyPath: #keyPath(WKWebView.estimatedProgress))
    }

    override func observeValue(forKeyPath keyPath: String?, of object: Any?,
                              change: [NSKeyValueChangeKey: Any]?, context: UnsafeMutableRawPointer?) {
        guard keyPath == #keyPath(WKWebView.estimatedProgress) else { return }
        let p = webView.estimatedProgress
        DispatchQueue.main.async { self.progress = p }
    }

    @objc private func onRefresh() {
        Haptics.light()
        if webView.url == nil, let b = currentBase {
            load(base: b)
        } else {
            webView.reload()
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.5) { [weak self] in
            self?.webView.scrollView.refreshControl?.endRefreshing()
        }
    }

    func load(base: String) {
        guard currentBase != base || webView.url == nil else { return }
        currentBase = base
        guard let url = URL(string: base + "/") else { return }
        loaded = false
        var req = URLRequest(url: url)
        req.cachePolicy = .useProtocolCachePolicy
        req.timeoutInterval = 20
        webView.load(req)
    }

    func reload() {
        if let b = currentBase { load(base: b) } else { webView.reload() }
    }

    /// 在当前线路上加载指定路径（/home、/login）
    func loadPath(_ path: String) {
        guard let b = currentBase, let url = URL(string: b + path) else { return }
        loaded = false
        var req = URLRequest(url: url)
        req.cachePolicy = .reloadIgnoringLocalCacheData
        req.timeoutInterval = 20
        webView.load(req)
    }

    /// 换线路：清掉当前页再加载
    func switchLine(to base: String) {
        currentBase = base
        loaded = false
        guard let url = URL(string: base + "/") else { return }
        webView.load(URLRequest(url: url))
    }

    // MARK: - JS

    func js(_ code: String, completion: ((Any?) -> Void)? = nil) {
        DispatchQueue.main.async {
            self.webView.evaluateJavaScript(code) { result, _ in
                completion?(result)
            }
        }
    }

    /// 通用异步 JS：body 里可以直接写 await，返回值会自动等 Promise 结算
    func jsAsync(_ body: String, args: [String: Any] = [:], completion: ((Any?) -> Void)? = nil) {
        webView.callAsyncJavaScript(body, arguments: args, in: nil, in: .page) { result in
            var out: Any?
            if case .success(let v) = result { out = v }
            DispatchQueue.main.async { completion?(out) }
        }
    }

    /// 把导出的二进制交给系统分享面板（可存到「文件」、发微信、打印等）
    func shareData(_ data: Data, name: String, completion: ((Bool) -> Void)? = nil) {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(name)
        do {
            try data.write(to: url, options: .atomic)
        } catch {
            completion?(false)
            return
        }
        guard let root = RootPresenter.topViewController else {
            completion?(false)
            return
        }
        let vc = UIActivityViewController(activityItems: [url], applicationActivities: nil)
        if let pop = vc.popoverPresentationController {
            pop.sourceView = root.view
            pop.sourceRect = CGRect(x: root.view.bounds.midX, y: root.view.bounds.midY, width: 1, height: 1)
        }
        Haptics.medium()
        root.present(vc, animated: true) { completion?(true) }
    }

    func click(id: String) {
        Haptics.light()
        js("window.__accClick ? window.__accClick('\(id)') : (document.getElementById('\(id)')||{}).click && document.getElementById('\(id)').click();")
    }

    /// 按文字点击：站点按钮 id 会变，用可见文案更稳（取最内层且可见的可点节点）
    func clickText(_ keyword: String) {
        let kw = keyword
            .replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "'", with: "\\'")
        let code = """
        (function(kw){
          var nodes = Array.prototype.slice.call(
            document.querySelectorAll('button, a, [role="button"], .btn, .tab, .menu-item, li, div'));
          var best = null, bestDepth = -1;
          for (var i = 0; i < nodes.length; i++) {
            var n = nodes[i];
            var t = (n.innerText || '').replace(/\\s+/g, '');
            if (!t || t.indexOf(kw.replace(/\\s+/g, '')) < 0) { continue; }
            var r = n.getBoundingClientRect();
            if (r.width < 2 || r.height < 2) { continue; }
            var cs = window.getComputedStyle(n);
            if (cs.display === 'none' || cs.visibility === 'hidden' || cs.opacity === '0') { continue; }
            var depth = 0, p = n;
            while (p && p !== document.body) { depth++; p = p.parentElement; }
            if (depth > bestDepth) { best = n; bestDepth = depth; }
          }
          if (!best) { return false; }
          best.click();
          return true;
        })('\(kw)');
        """
        js(code)
    }

    func scrollTop() {
        js("window.__accScrollTop ? window.__accScrollTop() : window.scrollTo(0,0);")
    }

    func openRecords() {
        js("window.__accOpenRecords ? window.__accOpenRecords() : (function(){var s=document.getElementById('histSec'); if(s) s.scrollIntoView({behavior:'smooth',block:'start'});})();")
    }

    /// 切换模块：chk = 附表核查，cmp = 报告核对
    func setModule(_ which: String) {
        js("window.__accModule && window.__accModule('\(which)');")
    }

    /// 站点主题（占用站点自己的 localStorage 键，原生界面与网页保持一致）
    func applyTheme(_ k: String) {
        let code = """
        (function(k){
          try { localStorage.setItem('wudi_theme_v1', k); } catch (e) {}
          var sys = window.matchMedia && window.matchMedia('(prefers-color-scheme: dark)').matches;
          var dark = (k === 'dark') || (k === 'auto' && !!sys);
          var h = document.documentElement;
          h.setAttribute('data-theme', dark ? 'dark' : 'light');
          h.setAttribute('data-theme-mode', k);
        })('\(k)');
        """
        js(code)
    }

    // MARK: - 同源 API 通道（所有设置都走站点 JSON 接口，Cookie 与网页共用）

    func request(_ path: String, method: String = "GET", body: Any? = nil,
                 completion: @escaping (Int, Any?) -> Void) {
        var bodyText = ""
        if let body = body,
           JSONSerialization.isValidJSONObject(body),
           let d = try? JSONSerialization.data(withJSONObject: body, options: []),
           let s = String(data: d, encoding: .utf8) {
            bodyText = s
        }
        let code = """
        var status = -1;
        var out = null;
        try {
          var opt = { method: M, credentials: 'include' };
          if (B) {
            opt.headers = { 'Content-Type': 'application/json' };
            opt.body = B;
          }
          var r = await fetch(P, opt);
          status = r.status;
          try { out = await r.json(); } catch (e2) { out = null; }
        } catch (e) {
          status = -1;
        }
        return { status: status, body: out };
        """
        webView.callAsyncJavaScript(code, arguments: ["P": path, "M": method, "B": bodyText], in: nil, in: .page) { result in
            var st = -1
            var out: Any?
            if case .success(let value) = result, let d = value as? [String: Any] {
                st = (d["status"] as? NSNumber)?.intValue ?? -1
                out = d["body"]
            }
            DispatchQueue.main.async { completion(st, out) }
        }
    }

    /// 读站点公开但需 apiToken 的接口（/api/site、/api/notice 等），token 取自页面里的 ADMIN_CONFIG
    func brandJSON(_ path: String, completion: @escaping (Int, Any?) -> Void) {
        let code = """
        var status = -1;
        var out = null;
        try {
          var cfg = window.ADMIN_CONFIG || {};
          var tk = String(cfg.apiToken || cfg.tok || '');
          var opt = { method: 'GET', credentials: 'include', cache: 'no-store', headers: {} };
          if (tk) { opt.headers['X-Api-Token'] = tk; }
          var r = await fetch(P, opt);
          status = r.status;
          try { out = await r.json(); } catch (e2) { out = null; }
        } catch (e) { status = -1; }
        return { status: status, body: out };
        """
        webView.callAsyncJavaScript(code, arguments: ["P": path], in: nil, in: .page) { result in
            var st = -1
            var out: Any?
            if case .success(let value) = result, let d = value as? [String: Any] {
                st = (d["status"] as? NSNumber)?.intValue ?? -1
                out = d["body"]
            }
            DispatchQueue.main.async { completion(st, out) }
        }
    }

    /// 读需要 apiToken 的图片（站点 LOGO），返回 base64
    func brandBase64(_ path: String, completion: @escaping (String) -> Void) {
        let code = """
        try {
          var cfg = window.ADMIN_CONFIG || {};
          var tk = String(cfg.apiToken || cfg.tok || '');
          var opt = { method: 'GET', credentials: 'include', cache: 'no-store', headers: {} };
          if (tk) { opt.headers['X-Api-Token'] = tk; }
          var r = await fetch(P, opt);
          if (!r.ok) { return ''; }
          var bl = await r.blob();
          var buf = await bl.arrayBuffer();
          var bytes = new Uint8Array(buf);
          var s = '';
          var CH = 0x8000;
          for (var i = 0; i < bytes.length; i += CH) {
            s += String.fromCharCode.apply(null, bytes.subarray(i, i + CH));
          }
          return btoa(s);
        } catch (e) { return ''; }
        """
        webView.callAsyncJavaScript(code, arguments: ["P": path], in: nil, in: .page) { result in
            var s = ""
            if case .success(let value) = result, let str = value as? String { s = str }
            DispatchQueue.main.async { completion(s) }
        }
    }

    /// 读取当前会话（账号名 + 角色）
    func fetchSession(completion: @escaping (String?, String?) -> Void) {
        let code = """
        try {
          var r = await fetch('/api/sess', { credentials: 'include' });
          var b = await r.json();
          if (b && b.ok && b.name) { return { name: String(b.name), role: String(b.role || '') }; }
          return { name: '', role: '' };
        } catch (e) { return { name: '', role: '' }; }
        """
        webView.callAsyncJavaScript(code, arguments: [:], in: nil, in: .page) { result in
            var nm: String?
            var role: String?
            if case .success(let value) = result, let d = value as? [String: Any] {
                let n = (d["name"] as? String) ?? ""
                if !n.isEmpty {
                    nm = n
                    role = (d["role"] as? String) ?? ""
                }
            }
            DispatchQueue.main.async { completion(nm, role) }
        }
    }

    // MARK: - 原生登录（在站点同源页面里发请求，Cookie 与设备指纹都和网页一致）

    func login(name: String, pwd: String, force: Bool, cap: String = "", completion: @escaping (Int, [String: Any]) -> Void) {
        let code = """
        const r = await fetch('/api/login', {
          method: 'POST',
          credentials: 'include',
          headers: { 'Content-Type': 'application/json' },
          body: JSON.stringify({ name: N, pwd: P, force: F, cap: C })
        });
        let b = {};
        try { b = await r.json(); } catch (e) { b = {}; }
        return { status: r.status, body: b };
        """
        webView.callAsyncJavaScript(code, arguments: ["N": name, "P": pwd, "F": force, "C": cap], in: nil, in: .page) { result in
            var status = -1
            var body: [String: Any] = [:]
            if case .success(let value) = result, let d = value as? [String: Any] {
                status = (d["status"] as? NSNumber)?.intValue ?? -1
                body = (d["body"] as? [String: Any]) ?? [:]
            }
            DispatchQueue.main.async { completion(status, body) }
        }
    }

    func logout(completion: @escaping () -> Void) {
        let code = """
        try { await fetch('/api/logout', { method: 'POST', credentials: 'include' }); } catch (e) {}
        return true;
        """
        webView.callAsyncJavaScript(code, arguments: [:], in: nil, in: .page) { _ in
            DispatchQueue.main.async { completion() }
        }
    }

    func fetchSessionName(completion: @escaping (String?) -> Void) {
        let code = """
        try {
          const r = await fetch('/api/sess', { credentials: 'include' });
          const b = await r.json();
          return (b && b.ok && b.name) ? String(b.name) : '';
        } catch (e) { return ''; }
        """
        webView.callAsyncJavaScript(code, arguments: [:], in: nil, in: .page) { result in
            var name: String?
            if case .success(let value) = result, let s = value as? String, !s.isEmpty { name = s }
            DispatchQueue.main.async { completion(name) }
        }
    }

    /// 判断当前文档是主页还是登录页
    func detectPage(_ completion: @escaping (PageKind) -> Void) {
        let code = "(function(){ if (document.getElementById('chkSec')) return 'app'; if (document.getElementById('lgGo')) return 'login'; return 'other'; })()"
        webView.evaluateJavaScript(code) { result, _ in
            let s = (result as? String) ?? "other"
            let kind: PageKind = s == "app" ? .app : (s == "login" ? .login : .other)
            DispatchQueue.main.async { completion(kind) }
        }
    }

    // MARK: - 桥接

    private func reply(_ id: String, ok: Bool, data: Any) {
        var json = "null"
        if JSONSerialization.isValidJSONObject(data),
           let d = try? JSONSerialization.data(withJSONObject: data, options: []),
           let s = String(data: d, encoding: .utf8) {
            json = s
        } else if let s = data as? String,
                  let d = try? JSONSerialization.data(withJSONObject: [s], options: []),
                  let arr = String(data: d, encoding: .utf8) {
            // 取数组里的字符串，避免手写转义
            json = String(arr.dropFirst().dropLast())
        }
        let flag = ok ? "true" : "false"
        js("window.__accResolve && window.__accResolve('\(id)', \(flag), \(json));")
    }

    private func writeFile(_ payload: [String: Any], id: String) {
        guard let b64 = payload["data"] as? String, !b64.isEmpty else {
            reply(id, ok: false, data: "文件内容为空")
            return
        }
        guard let raw = Data(base64Encoded: b64, options: .ignoreUnknownCharacters) else {
            reply(id, ok: false, data: "文件内容解析失败")
            return
        }
        let rel = (payload["path"] as? String) ?? "AiChaCha/下载文件.bin"
        let dirKind = (payload["directory"] as? String) ?? "DOCUMENTS"
        let fm = FileManager.default
        let baseDir: URL
        if dirKind.uppercased() == "CACHE" {
            baseDir = fm.urls(for: .cachesDirectory, in: .userDomainMask)[0]
        } else {
            baseDir = fm.urls(for: .documentDirectory, in: .userDomainMask)[0]
        }
        let target = baseDir.appendingPathComponent(rel)
        do {
            try fm.createDirectory(at: target.deletingLastPathComponent(), withIntermediateDirectories: true)
            try raw.write(to: target, options: .atomic)
            reply(id, ok: true, data: ["uri": target.absoluteString, "size": raw.count])
        } catch {
            reply(id, ok: false, data: error.localizedDescription)
        }
    }

    private func share(_ payload: [String: Any], id: String) {
        var items: [Any] = []
        if let files = payload["files"] as? [String] {
            for f in files {
                if let u = URL(string: f), u.isFileURL, FileManager.default.fileExists(atPath: u.path) {
                    items.append(u)
                } else if FileManager.default.fileExists(atPath: f) {
                    items.append(URL(fileURLWithPath: f))
                }
            }
        }
        if let text = payload["title"] as? String, items.isEmpty {
            items.append(text)
        }
        guard !items.isEmpty, let root = RootPresenter.topViewController else {
            reply(id, ok: false, data: "没有可分享的文件")
            return
        }
        let vc = UIActivityViewController(activityItems: items, applicationActivities: nil)
        if let pop = vc.popoverPresentationController {
            pop.sourceView = root.view
            pop.sourceRect = CGRect(x: root.view.bounds.midX, y: root.view.bounds.maxY, width: 1, height: 1)
        }
        Haptics.medium()
        root.present(vc, animated: true) { [weak self] in self?.reply(id, ok: true, data: ["shared": true]) }
    }
}

extension WebController: WKScriptMessageHandler {
    func userContentController(_ userContentController: WKUserContentController,
                              didReceive message: WKScriptMessage) {
        guard message.name == "accNative",
              let body = message.body as? [String: Any],
              let id = body["id"] as? String,
              let method = body["method"] as? String else { return }
        let payload = (body["payload"] as? [String: Any]) ?? [:]
        switch method {
        case "writeFile":
            writeFile(payload, id: id)
        case "share":
            share(payload, id: id)
        default:
            reply(id, ok: false, data: "未知方法 \(method)")
        }
    }
}

extension WebController: WKNavigationDelegate {
    func webView(_ webView: WKWebView, didStartProvisionalNavigation navigation: WKNavigation!) {
        loaded = false
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        loaded = true
        lastError = nil
        currentHost = webView.url?.host ?? ""
        Haptics.light()
        detectPage { [weak self] kind in
            self?.onPageKind?(kind)
        }
    }

    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        loaded = true
        lastError = error.localizedDescription
    }

    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        let ns = error as NSError
        if ns.code == NSURLErrorCancelled { return }
        loaded = true
        lastError = error.localizedDescription
    }

    func webView(_ webView: WKWebView,
                 decidePolicyFor navigationAction: WKNavigationAction,
                 decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
        guard let url = navigationAction.request.url else {
            decisionHandler(.allow)
            return
        }
        let scheme = url.scheme?.lowercased() ?? ""
        if scheme == "http" || scheme == "https" {
            // 站内一律留在 App 里，外站丢给 Safari，避免 WebView 里迷路
            let host = url.host ?? ""
            let keepInside = host.hasSuffix("240513.xyz") || host.isEmpty
            if keepInside || navigationAction.targetFrame?.isMainFrame == false {
                decisionHandler(.allow)
            } else if navigationAction.navigationType == .linkActivated {
                UIApplication.shared.open(url)
                decisionHandler(.cancel)
            } else {
                decisionHandler(.allow)
            }
            return
        }
        if scheme == "tel" || scheme == "mailto" || scheme == "weixin" || scheme == "alipay" {
            UIApplication.shared.open(url)
        }
        decisionHandler(.cancel)
    }
}

extension WebController: WKUIDelegate {
    func webView(_ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration,
                 for navigationAction: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
        if let url = navigationAction.request.url { webView.load(URLRequest(url: url)) }
        return nil
    }

    func webView(_ webView: WKWebView, runJavaScriptAlertPanelWithMessage message: String,
                 initiatedByFrame frame: WKFrameInfo, completionHandler: @escaping () -> Void) {
        guard let root = RootPresenter.topViewController else { completionHandler(); return }
        let alert = UIAlertController(title: nil, message: message, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "好", style: .default) { _ in completionHandler() })
        root.present(alert, animated: true)
    }

    func webView(_ webView: WKWebView, runJavaScriptConfirmPanelWithMessage message: String,
                 initiatedByFrame frame: WKFrameInfo, completionHandler: @escaping (Bool) -> Void) {
        guard let root = RootPresenter.topViewController else { completionHandler(false); return }
        let alert = UIAlertController(title: nil, message: message, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "取消", style: .cancel) { _ in completionHandler(false) })
        alert.addAction(UIAlertAction(title: "确定", style: .default) { _ in completionHandler(true) })
        root.present(alert, animated: true)
    }
}

// MARK: - 小工具

enum Haptics {
    static func light() {
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
    }
    static func medium() {
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
    }
    static func select() {
        UISelectionFeedbackGenerator().selectionChanged()
    }
    static func success() {
        UINotificationFeedbackGenerator().notificationOccurred(.success)
    }
}

enum RootPresenter {
    static var topViewController: UIViewController? {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        let window = scenes.flatMap { $0.windows }.first { $0.isKeyWindow } ?? scenes.first?.windows.first
        var vc = window?.rootViewController
        while let presented = vc?.presentedViewController { vc = presented }
        return vc
    }
}

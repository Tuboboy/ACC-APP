package com.acc.tb.web

import android.annotation.SuppressLint
import android.app.Activity
import android.graphics.Bitmap
import android.webkit.CookieManager
import android.webkit.JavascriptInterface
import android.webkit.WebResourceRequest
import android.webkit.WebSettings
import android.webkit.WebView
import android.webkit.WebViewClient
import com.acc.tb.BuildConfig
import org.json.JSONObject

/**
 * 站点会话：一个常驻 WebView 负责登录 / 会话续期 / API 同源请求（Cookie 与网页一致）。
 * 对应 iOS 的 WebController：登录不是在原生里发 HTTP，而是在站点同源页面里 fetch，
 * 这样设备指纹、Cookie、CSRF 行为都和网页版完全相同。
 */
class WebSession(private val activity: Activity) {

    var web: WebView? = null
        private set
    var ready = false
        private set

    private val pending = java.util.concurrent.ConcurrentHashMap<String, (String?) -> Unit>()
    private var seq = 0

    /**
     * 会话失联回调：页面上的桥接函数（`__srcList` / `loadHist`）不见了，
     * 基本就是被踢回登录页或 Cookie 已过期。由 MainActivity 挂上「自动补登」。
     */
    var onSessionLost: (() -> Unit)? = null

    @Volatile
    private var lostNotifiedAt = 0L

    /** 通知上层会话失联，5 秒内只报一次，避免多处同时失败把重登打好几遍 */
    fun notifySessionLost() {
        val now = System.currentTimeMillis()
        if (now - lostNotifiedAt < 5_000L) return
        lostNotifiedAt = now
        onSessionLost?.invoke()
    }

    inner class JsBridge {
        @JavascriptInterface
        fun post(id: String, json: String) {
            activity.runOnUiThread {
                pending.remove(id)?.invoke(json)
            }
        }
    }

    @SuppressLint("SetJavaScriptEnabled")
    fun create(): WebView {
        web?.let { return it }
        val w = WebView(activity)
        w.settings.apply {
            javaScriptEnabled = true
            domStorageEnabled = true
            databaseEnabled = true
            mediaPlaybackRequiresUserGesture = false
            mixedContentMode = WebSettings.MIXED_CONTENT_NEVER_ALLOW
            cacheMode = WebSettings.LOAD_DEFAULT
            userAgentString = userAgentString + " ACCAndroid/1.0.0"
        }
        CookieManager.getInstance().setAcceptCookie(true)
        CookieManager.getInstance().setAcceptThirdPartyCookies(w, false)
        w.addJavascriptInterface(JsBridge(), "ACCAndroid")
        w.webViewClient = object : WebViewClient() {
            override fun onPageStarted(view: WebView?, url: String?, favicon: Bitmap?) {
                ready = false
            }

            override fun onPageFinished(view: WebView?, url: String?) {
                ready = true
            }

            override fun shouldOverrideUrlLoading(view: WebView?, request: WebResourceRequest?): Boolean {
                val u = request?.url?.toString() ?: return false
                return !u.startsWith(BuildConfig.SITE_BASE)
            }
        }
        w.loadUrl(BuildConfig.SITE_BASE + "/")
        web = w
        return w
    }

    /** 在当前线路上加载指定路径（/home、/login），对应 iOS WebController.loadPath */
    fun loadPath(path: String) {
        val w = web ?: return
        ready = false
        w.loadUrl(BuildConfig.SITE_BASE + path)
    }

    fun destroy() {
        web?.destroy()
        web = null
        ready = false
        pending.clear()
    }

    /** 在站点同源页面里跑一段 async 函数体，返回值以 JSON 串回调 */
    fun eval(body: String, cb: ((String?) -> Unit)? = null) {
        val w = web ?: run { cb?.invoke(null); return }
        val id = "c${++seq}"
        if (cb != null) pending[id] = cb
        val js = """
            (function(){
              var __id = ${JSONObject.quote(id)};
              function __post(v){
                try { ACCAndroid.post(__id, JSON.stringify(v === undefined ? null : v)); } catch(e) {}
              }
              try {
                Promise.resolve((async function(){ $body })()).then(__post)
                  .catch(function(e){ __post({__error: String((e && e.message) || e)}); });
              } catch(e) { __post({__error: String((e && e.message) || e)}); }
            })();
        """.trimIndent()
        w.post {
            w.evaluateJavascript(js, null)
        }
    }

    /** 登录：与 iOS WebController.login 完全一致的请求体 */
    fun login(name: String, pwd: String, force: Boolean, cap: String = "", cb: (Int, JSONObject) -> Unit) {
        val body = """
            const r = await fetch('/api/login', {
              method: 'POST',
              credentials: 'include',
              headers: { 'Content-Type': 'application/json' },
              body: JSON.stringify({ name: ${JSONObject.quote(name)}, pwd: ${JSONObject.quote(pwd)}, force: $force, cap: ${JSONObject.quote(cap)} })
            });
            let b = {};
            try { b = await r.json(); } catch (e) { b = {}; }
            return { status: r.status, body: b };
        """.trimIndent()
        eval(body) { raw ->
            var status = -1
            var obj = JSONObject()
            try {
                val o = JSONObject(raw ?: "{}")
                status = o.optInt("status", -1)
                obj = o.optJSONObject("body") ?: JSONObject()
            } catch (_: Exception) {
            }
            cb(status, obj)
        }
    }

    /**
     * 会话探活：`/api/sess` 正常返回才说明 Cookie 还有效，同时也把 15 分钟滑动过期往后推。
     * 由 MainActivity 每隔几分钟调一次，避免 App 挂后台一会儿就掉线。
     */
    fun touch(cb: (Boolean) -> Unit) {
        eval(
            """
            try {
              const r = await fetch('/api/sess', { credentials: 'include', cache: 'no-store' });
              const b = await r.json();
              return !!(b && b.ok && b.sid);
            } catch (e) { return false; }
            """.trimIndent(),
        ) { raw -> cb(raw?.trim() == "true") }
    }

    /** 取当前会话 id（Cookie 由 WebView 自动带上） */
    fun fetchSid(cb: (String) -> Unit) {
        eval(
            """
            try {
              const r = await fetch('/api/sess', { credentials: 'include', cache: 'no-store' });
              const b = await r.json();
              return (b && b.ok && b.sid) ? String(b.sid) : '';
            } catch (e) { return ''; }
            """.trimIndent(),
        ) { raw ->
            cb(raw?.trim('"')?.takeIf { it != "null" } ?: "")
        }
    }

    /** 同源请求任意接口，回调成功态与 JSON 文本 */
    fun fetch(path: String, method: String, body: String?, cb: (Int, String) -> Unit) {
        val bodyArg = if (body == null) "null" else JSONObject.quote(body)
        eval(
            """
            const opt = { method: ${JSONObject.quote(method)}, credentials: 'include', cache: 'no-store' };
            const bd = $bodyArg;
            if (bd !== null) { opt.headers = { 'Content-Type': 'application/json' }; opt.body = bd; }
            const r = await fetch(${JSONObject.quote(path)}, opt);
            let t = '';
            try { t = await r.text(); } catch (e) { t = ''; }
            return { status: r.status, text: t };
            """.trimIndent(),
        ) { raw ->
            var st = -1
            var txt = ""
            try {
                val o = JSONObject(raw ?: "{}")
                st = o.optInt("status", -1)
                txt = o.optString("text", "")
            } catch (_: Exception) {
            }
            cb(st, txt)
        }
    }
}

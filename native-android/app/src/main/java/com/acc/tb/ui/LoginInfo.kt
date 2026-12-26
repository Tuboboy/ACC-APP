package com.acc.tb.ui

import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import com.acc.tb.BuildConfig
import com.acc.tb.web.WebSession
import org.json.JSONObject
import java.net.HttpURLConnection
import java.net.URL
import java.util.Calendar
import java.util.TimeZone

/**
 * 登录页要展示的站点信息（对齐 iOS LoginInfo.swift）：
 * /api/ping 探活拿版本、/api/site 拿站点名、/api/notice 拿公告与页脚文案。
 *
 * 探活走原生请求（不依赖 WebView 是否加载完），所以登录页一出现就能看到真实状态。
 */
class LoginInfo {
    var siteName by mutableStateOf("爱查查")
    var subtitle by mutableStateOf("报告附表 · 爱查查")
    var noticeLabel by mutableStateOf("公告")
    var noticeText by mutableStateOf("")
    var noticeOn by mutableStateOf(false)
    var version by mutableStateOf("")
    var versionOk by mutableStateOf(true)
    var online by mutableStateOf(true)
    var foot by mutableStateOf("Copyright © 涂博")

    /** 断网/失联时统一显示「未连接」，恢复后回到真实版本 */
    val versionDisplay: String get() = if (!online) "未连接" else version.ifEmpty { "检测中…" }
    val versionLive: Boolean get() = online && versionOk

    /** 站点从 2026-12-01 00:00（+08:00）开始计时 */
    private val uptimeStart: Long = run {
        val c = Calendar.getInstance(TimeZone.getTimeZone("GMT+8"))
        c.clear()
        c.set(2026, Calendar.DECEMBER, 1, 0, 0, 0)
        c.timeInMillis
    }

    fun uptimeText(now: Long = System.currentTimeMillis()): String {
        val s = ((now - uptimeStart) / 1000).coerceAtLeast(0)
        val d = s / 86400
        val h = (s % 86400) / 3600
        val m = (s % 3600) / 60
        val sec = s % 60
        return "本站已安全运行 ${d}天${h}小时${m}分${sec}秒"
    }

    fun start(session: WebSession) {
        ping()
        loadBrand(session)
        loadNotice(session)
    }

    /** 原生探活：/api/ping -> { ver, ok } */
    fun ping(onDone: ((Boolean) -> Unit)? = null) {
        Thread {
            val pair = fetchPing()
            android.os.Handler(android.os.Looper.getMainLooper()).post {
                if (pair != null) {
                    val (v, ok) = pair
                    if (v.isNotEmpty()) version = v
                    versionOk = ok
                    online = true
                } else {
                    versionOk = false
                    online = false
                }
                onDone?.invoke(pair != null)
            }
        }.start()
    }

    private fun fetchPing(): Pair<String, Boolean>? {
        return try {
            val url = URL(BuildConfig.SITE_BASE + "/api/ping?t=" + (System.currentTimeMillis() / 1000))
            val c = url.openConnection() as HttpURLConnection
            c.connectTimeout = 4000
            c.readTimeout = 4000
            c.useCaches = false
            c.setRequestProperty(
                "User-Agent",
                "Mozilla/5.0 (Linux; Android 14) AppleWebKit/537.36 (KHTML, like Gecko) Mobile Safari/537.36 ACCAndroid",
            )
            val code = c.responseCode
            val body = (if (code in 200..499) c.inputStream else c.errorStream)
                ?.bufferedReader()?.use { it.readText() } ?: ""
            c.disconnect()
            if (body.isEmpty()) return null
            val o = JSONObject(body)
            val ver = o.optString("ver", "")
            val ok = if (o.has("ok")) o.optBoolean("ok", true) else true
            ver to ok
        } catch (_: Exception) {
            null
        }
    }

    /** 站点名（/api/site 的 login.name） */
    fun loadBrand(session: WebSession) {
        session.fetch("/api/site", "GET", null) { st, txt ->
            if (st != 200) return@fetch
            runCatching {
                val site = JSONObject(txt).optJSONObject("site") ?: return@runCatching
                val login = site.optJSONObject("login") ?: return@runCatching
                val n = login.optString("name", "").trim()
                if (n.isNotEmpty()) siteName = n
            }
        }
    }

    /** 公告与页脚（/api/notice 的 notice 块，字段口径与网页端一致） */
    fun loadNotice(session: WebSession) {
        session.fetch("/api/notice", "GET", null) { st, txt ->
            if (st != 200) return@fetch
            runCatching {
                val n = JSONObject(txt).optJSONObject("notice") ?: return@runCatching
                var on = n.optBoolean("enabled", true)
                val lg = n.optJSONObject("lg")
                if (lg != null) {
                    if (!lg.optBoolean("enabled", true)) on = false
                    val t = lg.optString("text", "").trim()
                    if (t.isNotEmpty()) noticeText = t
                }
                if (noticeText.isEmpty()) noticeText = n.optString("text", "").trim()
                val lbl = n.optString("label", "")
                if (lbl.isNotEmpty()) noticeLabel = lbl
                noticeText = noticeText.replace("{组数}", "9")
                noticeOn = on && noticeText.isNotEmpty()
                val f = n.optJSONObject("foot")
                if (f != null) {
                    if (!f.optBoolean("enabled", true)) {
                        foot = ""
                    } else {
                        val t = f.optString("text", "").trim()
                        foot = t.ifEmpty { "Copyright © 涂博" }
                    }
                }
            }
        }
    }
}

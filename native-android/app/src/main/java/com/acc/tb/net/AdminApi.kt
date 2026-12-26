package com.acc.tb.net

import android.content.Context
import com.acc.tb.data.Prefs
import com.acc.tb.rep.ReportPack
import org.json.JSONObject

/**
 * 管理端接口（对齐 iOS AdminAPI）：
 * 服务器 CORS 允许 X-Api-Token / X-Admin-Name / X-Admin-Pwd，
 * 所以管理员能力不用改服务端——带上管理名与口令即可。
 */
object AdminApi {
    val lines = listOf(
        "https://acc.v4.240513.xyz:6",
        "https://acc.240513.xyz",
        "https://acc.v6.240513.xyz:8",
    )

    var adminName: String = ""
        private set
    var adminPwd: String = ""
        private set

    val isVerified: Boolean get() = adminName.isNotEmpty()

    private fun ua() = "Mozilla/5.0 (iPhone; CPU iPhone OS 17_0 like Mac OS X) AppleWebKit/605.1.15 " +
        "(KHTML, like Gecko) Version/17.0 Mobile/15E148 Safari/604.1"

    /** 登录后直接用会话凭据配置管理身份（对齐 iOS AdminSession.configure） */
    fun configure(name: String, pwd: String) {
        if (name.isEmpty() || pwd.isEmpty()) return
        adminName = name
        adminPwd = pwd
    }

    /** 存/取管理员凭据（本地偏好，退出管理时清除） */
    fun remember(prefs: Prefs) {
        prefs.adminName = adminName
        prefs.adminPwd = adminPwd
    }

    fun restore(prefs: Prefs) {
        if (adminName.isEmpty()) {
            adminName = prefs.adminName
            adminPwd = prefs.adminPwd
        }
    }

    fun forget(prefs: Prefs? = null) {
        adminName = ""
        adminPwd = ""
        prefs?.let { prefs.adminName = ""; prefs.adminPwd = "" }
    }

    class Res(val code: Int, val obj: JSONObject?, val msg: String) {
        val ok: Boolean get() = obj != null
    }

    /** 会话可能被网页端刷新，401 时用它重取 sid（由 MainActivity 注入） */
    var sidRefresh: (() -> String)? = null

    /** 通用调用：依次试 4 条线路，网络错误换线；拿到 HTTP 响应即返回 */
    fun call(
        path: String,
        method: String = "GET",
        body: JSONObject? = null,
        timeout: Int = 20,
        name: String = adminName,
        pwd: String = adminPwd,
    ): Res {
        if (name.isEmpty()) return Res(0, null, "尚未验证管理员身份")
        val payload = body?.toString()?.toByteArray(Charsets.UTF_8)
        var lastMsg = "无法连接服务器"
        var refreshed = false
        for (base in lines) {
          var attempt = 0
          while (attempt < 2) {
            attempt++
            var conn: java.net.HttpURLConnection? = null
            try {
                val url = java.net.URL(base + path)
                conn = (url.openConnection() as java.net.HttpURLConnection).apply {
                    requestMethod = method
                    connectTimeout = timeout * 1000
                    readTimeout = timeout * 1000
                    useCaches = false
                    setRequestProperty("Accept", "application/json")
                    setRequestProperty("X-Api-Token", ReportPack.apiToken)
                    setRequestProperty("X-Admin-Name", name)
                    setRequestProperty("X-Admin-Pwd", pwd)
                    if (ReportPack.sid.isNotEmpty()) setRequestProperty("X-Sid", ReportPack.sid)
                    // 网页会话的 Cookie 一并带上（/api/oplog、/api/board 等只认登录态）
                    android.webkit.CookieManager.getInstance()
                        .getCookie(com.acc.tb.BuildConfig.SITE_BASE)
                        ?.takeIf { it.isNotEmpty() }?.let { setRequestProperty("Cookie", it) }
                    setRequestProperty("User-Agent", ua())
                    setRequestProperty("Referer", "$base/")
                    if (payload != null) {
                        setRequestProperty("Content-Type", "application/json")
                        doOutput = true
                        setFixedLengthStreamingMode(payload.size)
                        outputStream.use { it.write(payload) }
                    }
                }
                val code = conn.responseCode
                val text = (if (code in 200..299) conn.inputStream else conn.errorStream)
                    ?.use { String(it.readBytes(), Charsets.UTF_8) } ?: ""
                if (code == 401 && !refreshed) {
                    val fresh = sidRefresh?.invoke().orEmpty()
                    refreshed = true
                    if (fresh.isNotEmpty()) {
                        ReportPack.sid = fresh
                        conn.disconnect()
                        continue
                    }
                }
                if (code >= 400) {
                    val t = text.trim()
                    return Res(code, null, "服务器返回 HTTP $code" + if (t.isEmpty()) "" else "：" + t.take(120))
                }
                if (text.isBlank()) return Res(code, JSONObject(), "")
                val obj = runCatching { JSONObject(text) }.getOrNull()
                    ?: return Res(code, null, "数据解析失败：返回的不是 JSON 对象")
                return Res(code, obj, "")
            } catch (e: Exception) {
                lastMsg = e.message ?: e.toString()
            } finally {
                conn?.disconnect()
            }
            break
          }
        }
        return Res(-1, null, lastMsg)
    }

    /** 验证管理名 + 口令（用最小的用户列表请求试探） */
    fun verify(name: String, pwd: String): String? {
        val r = call("/api/users", name = name, pwd = pwd)
        if (!r.ok) return r.msg
        val users = r.obj?.optJSONArray("users")
            ?: return "管理接口未返回用户列表，请确认管理名与口令"
        if (users.length() < 0) return "管理接口未返回用户列表"
        adminName = name
        adminPwd = pwd
        return null
    }
}

package com.acc.tb.net

import org.json.JSONObject

/**
 * 全局设置的数据层（对齐 iOS SettingsStore）：全部走站点 JSON 接口，
 * 带管理凭据 + 会话 Cookie（AdminApi.call 里已经处理好）。
 */
object SettingsApi {

    class Sec(
        var slide: Boolean = true,
        var maxPerUser: Int = 300,
        var trashDays: Int = 15,
        var pwdMin: Int = 6,
    )

    class Site(
        var home: String = "",
        var login: String = "",
        var tab: String = "",
    )

    class TplVersion(val id: String, val name: String, val body: String, val ts: Double)

    class Tpl(
        var chk: List<TplVersion> = emptyList(),
        var cmp: List<TplVersion> = emptyList(),
        var chkDef: String = "",
        var cmpDef: String = "",
        var on: Boolean = true,
        var text: String = "",
        var color: String = "#f2f2f2",
        var size: Int = 110,
        var opacity: Int = 100,
        var angle: Int = 315,
    )

    private fun n(o: JSONObject?, k: String, dv: Int = 0): Int = o?.optInt(k, dv) ?: dv
    private fun s(o: JSONObject?, k: String, dv: String = ""): String {
        val v = o?.optString(k).orEmpty()
        return if (v.isEmpty() || v == "null") dv else v
    }

    // MARK: 会话与安全策略

    fun loadSec(): Pair<Sec?, String> {
        val r = AdminApi.call("/api/seccfg")
        if (!r.ok) return null to r.msg
        val cfg = r.obj?.optJSONObject("cfg") ?: JSONObject()
        return Sec(
            slide = n(cfg, "slide", 1) != 0,
            maxPerUser = n(cfg, "maxPerUser", 300),
            trashDays = n(cfg, "trashDays", 15),
            pwdMin = n(cfg, "pwdMin", 6),
        ) to ""
    }

    fun saveSec(sec: Sec): String? {
        val body = JSONObject().apply {
            put(
                "cfg", JSONObject().apply {
                    put("slide", if (sec.slide) 1 else 0)
                    put("maxPerUser", sec.maxPerUser)
                    put("trashDays", sec.trashDays)
                    put("pwdMin", sec.pwdMin)
                }
            )
        }
        val r = AdminApi.call("/api/seccfg", "POST", body)
        return if (r.ok) null else reason(r.code, r.msg)
    }

    // MARK: 站点名称

    fun loadSite(): Pair<Site?, String> {
        val r = AdminApi.call("/api/site")
        if (!r.ok) return null to r.msg
        val site = r.obj?.optJSONObject("site") ?: JSONObject()
        return Site(
            home = s(site.optJSONObject("home"), "name"),
            login = s(site.optJSONObject("login"), "name"),
            tab = s(site.optJSONObject("tab"), "name"),
        ) to ""
    }

    fun saveSite(site: Site): String? {
        fun one(v: String) = JSONObject().apply { put("name", v) }
        val body = JSONObject().apply {
            put(
                "site", JSONObject().apply {
                    put("home", one(site.home))
                    put("login", one(site.login))
                    put("tab", one(site.tab))
                }
            )
        }
        val r = AdminApi.call("/api/site", "POST", body)
        return if (r.ok) null else reason(r.code, r.msg)
    }

    // MARK: 模板与水印

    private fun versions(o: JSONObject?): List<TplVersion> {
        val arr = o?.optJSONArray("versions") ?: return emptyList()
        return (0 until arr.length()).mapNotNull { i ->
            val v = arr.optJSONObject(i) ?: return@mapNotNull null
            TplVersion(
                id = s(v, "id"),
                name = s(v, "name", "未命名模板"),
                body = s(v, "body"),
                ts = v.optDouble("ts", 0.0),
            )
        }
    }

    private fun applyTpl(tpl: JSONObject?, cur: Tpl) {
        val chk = tpl?.optJSONObject("chk") ?: JSONObject()
        val cmp = tpl?.optJSONObject("cmp") ?: JSONObject()
        cur.chk = versions(chk)
        cur.cmp = versions(cmp)
        cur.chkDef = s(chk, "def")
        cur.cmpDef = s(cmp, "def")
        val wm = tpl?.optJSONObject("wm") ?: JSONObject()
        if (wm.length() > 0) {
            cur.on = wm.optInt("on", 1) != 0
            cur.text = s(wm, "text", cur.text)
            cur.color = s(wm, "color", cur.color)
            cur.size = wm.optInt("size", cur.size)
            cur.opacity = wm.optInt("opacity", cur.opacity)
            cur.angle = wm.optInt("angle", cur.angle)
        }
    }

    fun loadTpl(): Pair<Tpl?, String> {
        val r = AdminApi.call("/api/tpl")
        if (!r.ok) return null to r.msg
        val tpl = Tpl()
        applyTpl(r.obj?.optJSONObject("tpl"), tpl)
        return tpl to ""
    }

    /** action: wm / def / del / reset / save */
    fun tplAction(action: String, extra: JSONObject.() -> Unit = {}): JSONObject? {
        val body = JSONObject().apply {
            put("action", action)
            extra()
        }
        val r = AdminApi.call("/api/tpl", "POST", body)
        return if (r.ok) r.obj else null
    }

    fun saveWatermark(t: Tpl): String? {
        val body = JSONObject().apply {
            put("action", "wm")
            put(
                "wm", JSONObject().apply {
                    put("on", t.on)
                    put("text", t.text)
                    put("color", t.color)
                    put("size", t.size)
                    put("opacity", t.opacity)
                    put("angle", t.angle)
                }
            )
        }
        val r = AdminApi.call("/api/tpl", "POST", body)
        return if (r.ok) null else reason(r.code, r.msg)
    }

    fun saveTemplate(kind: String, id: String, name: String, bodyText: String): String? {
        val body = JSONObject().apply {
            put("action", "save")
            put("kind", kind)
            put("id", id)
            put("name", name)
            put("body", bodyText)
        }
        val r = AdminApi.call("/api/tpl", "POST", body)
        return if (r.ok) null else reason(r.code, r.msg)
    }

    private fun reason(code: Int, msg: String): String = when {
        code == 401 -> "需要管理员权限，或登录口令不正确"
        code == 400 -> "参数不合法"
        msg.isNotEmpty() -> msg
        else -> "服务器返回 HTTP $code"
    }
}

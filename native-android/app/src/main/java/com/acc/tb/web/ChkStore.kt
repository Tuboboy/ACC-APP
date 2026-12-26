package com.acc.tb.web

import android.util.Base64
import org.json.JSONObject
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale

/**
 * 站点侧数据（核查记录 / 服务器上的附表原件），对齐 iOS ChkModel 里的
 * loadHistory / loadSrcFiles / fetchSrc —— 都在隐藏 WebView 的站点同源页面里跑，
 * 这样 localStorage 里的核查记录、账号会话与网页版完全一致。
 */
object ChkStore {

    data class HistRow(
        val idx: Int,
        val ts: Double,
        val file: String,
        val verdict: String,
        val probCount: Int,
        val projTotal: Int,
        val failProjects: Int,
        val itemsAll: Int,
        val itemsFailAll: Int,
        val firstName: String,
        val codeCount: Int,
        val hasData: Boolean,
        val manOnly: Boolean,
    ) {
        val pass: Boolean get() = verdict == "通过"
        val displayName: String get() = project(firstName, projTotal).ifEmpty { file.ifEmpty { "（未命名）" } }
        val timeText: String
            get() = SimpleDateFormat("MM-dd HH:mm", Locale.US).format(Date(ts.toLong()))
    }

    data class SrcFile(val id: String, val name: String, val size: Long, val ts: Double)

    fun project(firstName: String, total: Int): String {
        val n = firstName.trim()
        if (n.isEmpty()) return ""
        if (total <= 1) return n
        return n + "等" + total + "个项目"
    }

    fun loadHistory(session: WebSession, cb: (List<HistRow>, Boolean) -> Unit) {
        val code = """
            if (typeof loadHist !== 'function') { return { ok: false, bridge: false, rows: [] }; }
            var arr = loadHist() || [];
            var rows = [];
            for (var i = 0; i < arr.length; i++) {
              var r = arr[i] || {};
              rows.push({
                idx: i, ts: Number(r.ts || 0), file: String(r.file || ''),
                verdict: String(r.verdict || ''), probCount: Number(r.probCount || 0),
                projTotal: Number(r.projTotal || 0), failProjects: Number(r.failProjects || 0),
                itemsAll: Number(r.itemsAll || 0), itemsFailAll: Number(r.itemsFailAll || 0),
                firstName: String(r.firstName || ''), codeCount: (r.codes || []).length,
                hasData: !!r.data, manOnly: !!r.manOnly
              });
            }
            return { ok: true, rows: rows };
        """.trimIndent()
        session.eval(code) { raw ->
            val out = ArrayList<HistRow>()
            var bridgeOk = true
            runCatching {
                val o = JSONObject(raw ?: "{}")
                bridgeOk = o.optBoolean("bridge", true)
                val rows = o.optJSONArray("rows") ?: return@runCatching
                for (i in 0 until rows.length()) {
                    val r = rows.optJSONObject(i) ?: continue
                    out.add(
                        HistRow(
                            idx = r.optInt("idx"),
                            ts = r.optDouble("ts"),
                            file = r.optString("file"),
                            verdict = r.optString("verdict"),
                            probCount = r.optInt("probCount"),
                            projTotal = r.optInt("projTotal"),
                            failProjects = r.optInt("failProjects"),
                            itemsAll = r.optInt("itemsAll"),
                            itemsFailAll = r.optInt("itemsFailAll"),
                            firstName = r.optString("firstName"),
                            codeCount = r.optInt("codeCount"),
                            hasData = r.optBoolean("hasData"),
                            manOnly = r.optBoolean("manOnly"),
                        )
                    )
                }
            }
            cb(out, bridgeOk)
        }
    }

    fun loadSrcFiles(session: WebSession, cb: (List<SrcFile>, String, Boolean) -> Unit) {
        val code = """
            if (typeof window.__srcList !== 'function') { return { ok: false, bridge: false, msg: '正在连接账号服务器…' }; }
            var list = await window.__srcList();
            var out = [];
            for (var i = 0; i < list.length; i++) {
              var x = list[i] || {};
              out.push({ id: String(x.id || ''), name: String(x.name || ''),
                         size: Number(x.size || 0), ts: Number(x.ts || x.mtime || 0) });
            }
            return { ok: true, items: out };
        """.trimIndent()
        session.eval(code) { raw ->
            val out = ArrayList<SrcFile>()
            var err = ""
            var bridgeOk = true
            runCatching {
                val o = JSONObject(raw ?: "{}")
                bridgeOk = o.optBoolean("bridge", true)
                if (!o.optBoolean("ok")) {
                    err = o.optString("msg").ifEmpty { "读取服务器附表列表失败" }
                    return@runCatching
                }
                val items = o.optJSONArray("items") ?: return@runCatching
                for (i in 0 until items.length()) {
                    val x = items.optJSONObject(i) ?: continue
                    val id = x.optString("id")
                    if (id.isEmpty()) continue
                    out.add(SrcFile(id, x.optString("name"), x.optLong("size"), x.optDouble("ts")))
                }
            }
            cb(out, err, bridgeOk)
        }
    }

    /** 服务器上的附表原件字节（站点里走 __srcFile 拿 blob，再转 base64 传回原生） */
    fun fetchSrc(session: WebSession, id: String, cb: (ByteArray?) -> Unit) {
        val code = """
            if (typeof window.__srcFile !== 'function') { return null; }
            var blob = await window.__srcFile(${JSONObject.quote(id)});
            if (!blob) { return null; }
            var b64 = await new Promise(function (res, rej) {
              var r = new FileReader();
              r.onload = function () { var s = String(r.result); res(s.slice(s.indexOf(',') + 1)); };
              r.onerror = function () { rej('read error'); };
              r.readAsDataURL(blob);
            });
            return b64;
        """.trimIndent()
        session.eval(code) { raw ->
            val b64 = raw?.trim('"')?.takeIf { it != "null" && it.isNotEmpty() }
            cb(b64?.let { runCatching { Base64.decode(it, Base64.DEFAULT) }.getOrNull() })
        }
    }
}

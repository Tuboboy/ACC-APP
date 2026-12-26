package com.acc.tb.ui.admin

import com.acc.tb.ui.AccSheetDialog

import android.util.Base64
import android.widget.Toast
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Refresh
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.Divider
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.acc.tb.data.AccCat
import com.acc.tb.data.FileStore
import com.acc.tb.net.AdminApi
import com.acc.tb.ui.Acc
import com.acc.tb.ui.GlassCard
import com.acc.tb.web.WebSession
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import org.json.JSONObject
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale

enum class RecKind(val label: String, val color: Color) {
    CHK("附表核查", Color(0xFF2F6FED)),
    MAN("金额一致性", Color(0xFF7A4BD0)),
    CMP("报告核对", Color(0xFF0E8C86)),
    REP("报告生成", Color(0xFFB4711B)),
}

class SiteRec(
    val kind: RecKind,
    val key: String,
    val user: String,
    val ts: Double,
    val title: String,
    val meta: String,
    val verdict: String,
    val isOK: Boolean,
    val raw: JSONObject,
) {
    val timeText: String
        get() = if (ts <= 0) "—" else SimpleDateFormat("M-d HH:mm", Locale.CHINA).format(Date(ts.toLong()))

    val fileBase: String
        get() {
            var s = title
            val dot = s.lastIndexOf('.')
            if (dot > 0) s = s.substring(0, dot)
            return s.replace("/", "_").replace(":", "_").trim()
        }

    val repId: String get() = raw.optString("id")
    val repExt: String
        get() {
            val fmt = raw.optString("fmt")
            if (fmt.isNotEmpty()) return fmt.lowercase()
            val n = raw.optString("name").lowercase()
            return when {
                n.endsWith(".xlsx") -> "xlsx"
                n.endsWith(".pdf") -> "pdf"
                else -> "docx"
            }
        }

    companion object {
        fun hist(d: JSONObject): SiteRec {
            val manOnly = d.optBoolean("manOnly")
            val ts = d.optDouble("ts", 0.0)
            val title = d.optString("file").ifEmpty { "核查记录" }
            return if (manOnly) {
                val man = d.optJSONObject("man") ?: JSONObject()
                val rows = man.optJSONArray("rows")?.length() ?: 0
                val bad = man.optJSONObject("stat")?.optInt("bad") ?: 0
                SiteRec(
                    RecKind.MAN, "h" + ts.toLong(), d.optString("user"), ts, title,
                    "比对 $rows 条 · 不一致 $bad 条",
                    if (bad > 0) "不一致 $bad" else "一致",
                    bad == 0, d,
                )
            } else {
                val prob = d.optInt("probCount")
                val fail = d.optInt("failProjects")
                val total = d.optInt("projTotal")
                val all = d.optDouble("itemsAll", 0.0)
                val badItems = d.optDouble("itemsFailAll", 0.0)
                val rate = if (all > 0) String.format(Locale.US, "%.1f", (all - badItems) / all * 100) else "100.0"
                val verdict = d.optString("verdict").ifEmpty { "—" }
                SiteRec(
                    RecKind.CHK, "h" + ts.toLong(), d.optString("user"), ts, title,
                    "问题 $prob · 涉及项目 $fail/$total · 通过率 $rate%",
                    verdict, verdict == "通过", d,
                )
            }
        }

        fun cmp(d: JSONObject): SiteRec {
            val st = d.optJSONObject("stat") ?: JSONObject()
            val bad = st.optInt("bad")
            val warn = st.optInt("warn")
            val compared = st.optInt("compared")
            val title = d.optString("title").ifEmpty { d.optString("doc") }.ifEmpty { "报告核对记录" }
            return SiteRec(
                RecKind.CMP, "c" + d.optString("id"), d.optString("user"), d.optDouble("ts", 0.0), title,
                "比对 $compared 项" + if (warn > 0) " · 提示 $warn 条" else "",
                if (bad > 0) "不一致 $bad" else "一致",
                bad == 0, d,
            )
        }

        fun rep(d: JSONObject): SiteRec {
            val projects = d.optInt("projects")
            val probs = d.optInt("probs")
            val size = d.optDouble("size", 0.0)
            val kb = if (size > 0) String.format(Locale.US, "%.0f KB", size / 1024) else "—"
            return SiteRec(
                RecKind.REP, "r" + d.optString("id"), d.optString("user"), d.optDouble("ts", 0.0),
                d.optString("name").ifEmpty { "报告文件" },
                "$projects 个项目 · 问题 $probs · $kb",
                d.optString("fmt").ifEmpty { "docx" }.uppercase(Locale.US),
                true, d,
            )
        }
    }
}

/** 账号记录（管理员只读）：/api/history?all=1、/api/cmprecs?all=1、/api/reports?all=1 */
@Composable
fun AdminRecordsScreen(session: WebSession) {
    val ctx = LocalContext.current
    val scope = rememberCoroutineScope()
    var recs by remember { mutableStateOf(listOf<SiteRec>()) }
    var loading by remember { mutableStateOf(false) }
    var err by remember { mutableStateOf("") }
    var tab by remember { mutableIntStateOf(-1) }
    var query by remember { mutableStateOf("") }
    var detail by remember { mutableStateOf<SiteRec?>(null) }
    var exporting by remember { mutableStateOf("") }

    fun load() {
        if (!AdminApi.isVerified) {
            err = "尚未验证管理员身份，请先在「用户管理」里验证一次"
            return
        }
        scope.launch {
            loading = true
            err = ""
            val out = withContext(Dispatchers.IO) {
                val list = ArrayList<SiteRec>()
                val fails = ArrayList<String>()
                val a = AdminApi.call("/api/history?all=1")
                if (a.ok) {
                    val arr = a.obj?.optJSONArray("records")
                    for (i in 0 until (arr?.length() ?: 0)) arr?.optJSONObject(i)?.let { list.add(SiteRec.hist(it)) }
                } else {
                    fails.add("核查记录")
                }
                val b = AdminApi.call("/api/cmprecs?all=1")
                if (b.ok) {
                    val arr = b.obj?.optJSONArray("records")
                    for (i in 0 until (arr?.length() ?: 0)) arr?.optJSONObject(i)?.let { list.add(SiteRec.cmp(it)) }
                } else {
                    fails.add("报告核对记录")
                }
                val c = AdminApi.call("/api/reports?all=1")
                if (c.ok) {
                    val arr = c.obj?.optJSONArray("records")
                    for (i in 0 until (arr?.length() ?: 0)) arr?.optJSONObject(i)?.let { list.add(SiteRec.rep(it)) }
                } else {
                    fails.add("报告生成记录")
                }
                list.sortByDescending { it.ts }
                Triple(list, fails, "")
            }
            val (list, fails, _) = out
            loading = false
            recs = list
            if (list.isEmpty() && fails.isNotEmpty()) {
                err = "读取失败（${fails.joinToString("、")}），请检查网络后重试"
            } else if (fails.isNotEmpty()) {
                err = "${fails.joinToString("、")}读取失败，已显示其余记录"
            }
        }
    }
    remember(Unit) { load(); Unit }

    fun save(data: ByteArray?, name: String, cat: AccCat) {
        if (data == null || data.isEmpty()) {
            err = "导出失败，可点「网页版」用原页面导出"
            return
        }
        val f = FileStore.save(ctx, data, name, cat)
        Toast.makeText(
            ctx,
            if (f != null) "已导出：$name" else "保存失败，请检查可用空间",
            Toast.LENGTH_SHORT,
        ).show()
    }

    fun blobB64(jsBody: String, onDone: (ByteArray?) -> Unit) {
        val code = """
            function b64(blob) { return blob; }
            $jsBody
        """.trimIndent()
        session.eval(code) { raw ->
            val s = runCatching { JSONObject(raw ?: "{}").optString("b64") }.getOrNull().orEmpty()
            if (s.isEmpty()) {
                onDone(null)
                return@eval
            }
            onDone(runCatching { Base64.decode(s, Base64.DEFAULT) }.getOrNull())
        }
    }

    fun export(rec: SiteRec) {
        if (exporting.isNotEmpty()) return
        val recJson = JSONObject.quote(rec.raw.toString())
        when (rec.kind) {
            RecKind.REP -> {
                exporting = "正在下载报告原件…"
                scope.launch {
                    val data = withContext(Dispatchers.IO) {
                        var out: ByteArray? = null
                        for (base in AdminApi.lines) {
                            try {
                                val url = java.net.URL(
                                    base + "/api/reports/file?id=" + android.net.Uri.encode(rec.repId)
                                )
                                val conn = (url.openConnection() as java.net.HttpURLConnection).apply {
                                    connectTimeout = 20000
                                    readTimeout = 60000
                                    setRequestProperty("X-Api-Token", com.acc.tb.rep.ReportPack.apiToken)
                                    setRequestProperty("X-Admin-Name", AdminApi.adminName)
                                    setRequestProperty("X-Admin-Pwd", AdminApi.adminPwd)
                    if (com.acc.tb.rep.ReportPack.sid.isNotEmpty()) setRequestProperty("X-Sid", com.acc.tb.rep.ReportPack.sid)
                    android.webkit.CookieManager.getInstance()
                        .getCookie(com.acc.tb.BuildConfig.SITE_BASE)
                        ?.takeIf { it.isNotEmpty() }?.let { setRequestProperty("Cookie", it) }
                                }
                                try {
                                    if (conn.responseCode == 200) {
                                        out = conn.inputStream.use { it.readBytes() }
                                    }
                                } finally {
                                    conn.disconnect()
                                }
                                if (out != null) break
                            } catch (_: Exception) {
                            }
                        }
                        out
                    }
                    exporting = ""
                    save(data, rec.fileBase + "." + rec.repExt, AccCat.Reports)
                }
            }
            RecKind.CMP -> {
                exporting = "正在生成核对结论…"
                blobB64(
                    """
                    var rec = $recJson;
                    if (typeof window.__cmpRecWordBlob !== 'function') { return { b64: '' }; }
                    var blob = null;
                    try { blob = await Promise.resolve(window.__cmpRecWordBlob(rec)); } catch (e) { return { b64: '' }; }
                    if (!blob) { return { b64: '' }; }
                    var buf = await blob.arrayBuffer();
                    var bytes = new Uint8Array(buf);
                    var s = '';
                    var CH = 0x8000;
                    for (var i = 0; i < bytes.length; i += CH) {
                      s += String.fromCharCode.apply(null, bytes.subarray(i, i + CH));
                    }
                    return { b64: btoa(s) };
                    """.trimIndent(),
                ) { data ->
                    exporting = ""
                    save(data, rec.fileBase + "-核对结论.docx", AccCat.Checks)
                }
            }
            else -> {
                exporting = "正在生成${if (rec.kind == RecKind.MAN) "Excel" else "Word"}…"
                val isXlsx = rec.kind == RecKind.MAN
                blobB64(
                    """
                    var rec = JSON.parse($recJson);
                    var blob = null;
                    try {
                      if ($isXlsx) {
                        if (window.__histXlsxBlob) { blob = window.__histXlsxBlob([rec]); }
                      } else if (window.__histDocxBlob) {
                        blob = window.__histDocxBlob([rec]);
                      }
                      blob = await Promise.resolve(blob);
                    } catch (e) { return { b64: '' }; }
                    if (!blob) { return { b64: '' }; }
                    var buf = await blob.arrayBuffer();
                    var bytes = new Uint8Array(buf);
                    var s = '';
                    var CH = 0x8000;
                    for (var i = 0; i < bytes.length; i += CH) {
                      s += String.fromCharCode.apply(null, bytes.subarray(i, i + CH));
                    }
                    return { b64: btoa(s) };
                    """.trimIndent(),
                ) { data ->
                    exporting = ""
                    save(data, rec.fileBase + if (isXlsx) ".xlsx" else ".docx", AccCat.Checks)
                }
            }
        }
    }

    val shown = recs.filter { r ->
        (tab < 0 || r.kind.ordinal == tab) &&
            (query.isBlank() || r.title.contains(query, true) || r.user.contains(query, true))
    }

    LazyColumn(
        Modifier.fillMaxSize(),
        verticalArrangement = Arrangement.spacedBy(10.dp),
        contentPadding = androidx.compose.foundation.layout.PaddingValues(16.dp, 8.dp, 16.dp, 24.dp),
    ) {
        item {
            GlassCard(Modifier.fillMaxWidth()) {
                Column(Modifier.padding(14.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        Text("账号记录", fontSize = 16.sp, fontWeight = FontWeight.Bold, color = Acc.Ink)
                        Spacer(Modifier.weight(1f))
                        if (loading) CircularProgressIndicator(Modifier.size(14.dp), strokeWidth = 2.dp, color = Acc.Brand)
                        Spacer(Modifier.width(8.dp))
                        Icon(
                            Icons.Filled.Refresh, null, tint = Acc.Brand,
                            modifier = Modifier.size(18.dp).clickable { load() },
                        )
                    }
                    Text(
                        "只读查看全部账号的核查、核对与报告记录；导出走站点引擎生成 Word / Excel。",
                        fontSize = 12.sp, color = Acc.Muted, lineHeight = 18.sp,
                    )
                    if (err.isNotEmpty()) Text(err, fontSize = 12.sp, color = Acc.Danger, lineHeight = 18.sp)
                    if (exporting.isNotEmpty()) Text(exporting, fontSize = 12.sp, color = Acc.Brand)
                    FlowRow(
                        horizontalArrangement = Arrangement.spacedBy(6.dp),
                        verticalArrangement = Arrangement.spacedBy(6.dp),
                    ) {
                        Chip("全部 ${recs.size}", tab < 0) { tab = -1 }
                        RecKind.entries.forEachIndexed { i, k ->
                            Chip("${k.label} ${recs.count { it.kind == k }}", tab == i) { tab = i }
                        }
                    }
                    com.acc.tb.ui.AccInput(
                        query, { query = it },
                        placeholder = "搜文件名或账号",
                        modifier = Modifier.fillMaxWidth(),
                        height = 40,
                    )
                }
            }
        }

        items(shown) { r ->
            GlassCard(Modifier.fillMaxWidth()) {
                Column(
                    Modifier.fillMaxWidth().clickable { detail = r }.padding(12.dp),
                    verticalArrangement = Arrangement.spacedBy(3.dp),
                ) {
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        Text(
                            r.kind.label,
                            fontSize = 10.sp,
                            color = r.kind.color,
                            modifier = Modifier
                                .clip(RoundedCornerShape(6.dp))
                                .background(r.kind.color.copy(alpha = 0.10f))
                                .padding(horizontal = 6.dp, vertical = 2.dp),
                        )
                        Spacer(Modifier.width(6.dp))
                        Text(
                            r.title, fontSize = 14.sp, color = Acc.Ink,
                            maxLines = 1, overflow = TextOverflow.Ellipsis,
                            modifier = Modifier.weight(1f),
                        )
                        Spacer(Modifier.width(8.dp))
                        Text(
                            r.verdict,
                            fontSize = 11.sp,
                            maxLines = 1,
                            softWrap = false,
                            color = if (r.isOK) Acc.Ok else Acc.Danger,
                        )
                    }
                    Text(
                        listOf(r.user.ifEmpty { "—" }, r.timeText, r.meta).joinToString(" · "),
                        fontSize = 11.sp, color = Acc.Muted2,
                    )
                }
            }
        }
        item { Spacer(Modifier.height(8.dp)) }
    }

    detail?.let { r ->
        AccSheetDialog(
            onDismissRequest = { detail = null },
            title = { Text(r.title, fontSize = 15.sp, color = Acc.Ink) },
            text = {
                Column(verticalArrangement = Arrangement.spacedBy(6.dp)) {
                    KVLine("类型", r.kind.label)
                    KVLine("账号", r.user.ifEmpty { "—" })
                    KVLine("时间", r.timeText)
                    KVLine("结论", r.verdict)
                    KVLine("摘要", r.meta)
                    Spacer(Modifier.height(4.dp))
                    Text(
                        if (r.kind == RecKind.REP) "点「导出原件」把服务器上的报告下载到文件管理。"
                        else "导出会复用站点引擎，生成与原网页一致的 Word / Excel。",
                        fontSize = 11.sp, color = Acc.Muted2, lineHeight = 17.sp,
                    )
                }
            },
            confirmButton = {
                TextButton(onClick = { val x = r; detail = null; export(x) }) {
                    Text(if (r.kind == RecKind.REP) "导出原件" else "导出", color = Acc.Brand)
                }
            },
            dismissButton = { TextButton(onClick = { detail = null }) { Text("关闭", color = Acc.Muted) } },
        )
    }
}

@Composable
private fun KVLine(k: String, v: String) {
    Row {
        Text(k, fontSize = 12.sp, color = Acc.Muted2, modifier = Modifier.width(52.dp))
        Text(v, fontSize = 12.sp, color = Acc.Ink, lineHeight = 18.sp)
    }
}

package com.acc.tb.ui

import android.os.Build
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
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
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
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
import com.acc.tb.net.AdminApi
import com.acc.tb.rep.ReportPack
import com.acc.tb.ui.admin.Chip
import com.acc.tb.ui.admin.MiniAction
import com.acc.tb.ui.admin.PrimaryButton
import com.acc.tb.ui.admin.Tag
import com.acc.tb.ui.admin.copyText
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import org.json.JSONObject
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale

// MARK: - 连接诊断

private class DiagLine(
    val base: String,
    val name: String,
    val ok: Boolean,
    val ms: Int,
    val ver: String,
    val note: String,
    val v4: Boolean,
    val v6: Boolean,
)

private fun diagLabel(base: String): String = when {
    base.contains("v4.") -> "电信服务器"
    base.contains("v6.") -> "联通服务器"
    base.contains("acc.240513.xyz") -> "主站"
    else -> "海外服务器"
}

private fun families(host: String): Pair<Boolean, Boolean> {
    fun has(v6: Boolean): Boolean = try {
        val addrs = java.net.InetAddress.getAllByName(host)
        if (v6) addrs.any { it is java.net.Inet6Address } else addrs.any { it is java.net.Inet4Address }
    } catch (e: Exception) {
        false
    }
    return has(false) to has(true)
}

@Composable
fun DiagScreen() {
    val ctx = LocalContext.current
    val scope = rememberCoroutineScope()
    var lines by remember { mutableStateOf(listOf<DiagLine>()) }
    var busy by remember { mutableStateOf(false) }
    var report by remember { mutableStateOf("") }

    fun run() {
        if (busy) return
        scope.launch {
            busy = true
            lines = emptyList()
            val out = withContext(Dispatchers.IO) {
                val targets = AdminApi.lines.filter { !it.contains("acc.240513.xyz") }
                    .sortedBy { if (it.contains("v4.")) 0 else if (it.contains("v6.")) 1 else 2 }
                val list = ArrayList<DiagLine>()
                for (base in targets) {
                    val t0 = System.currentTimeMillis()
                    var ok = false
                    var ver = ""
                    var note = ""
                    try {
                        val url = java.net.URL(base + "/api/ping")
                        val conn = (url.openConnection() as java.net.HttpURLConnection).apply {
                            connectTimeout = 8000
                            readTimeout = 8000
                            setRequestProperty("X-Api-Token", ReportPack.apiToken)
                        }
                        try {
                            val code = conn.responseCode
                            val text = (if (code in 200..299) conn.inputStream else conn.errorStream)
                                ?.use { String(it.readBytes(), Charsets.UTF_8) } ?: ""
                            ok = code < 400
                            note = "HTTP $code"
                            val o = runCatching { JSONObject(text) }.getOrNull()
                            ver = (o?.optString("ver").orEmpty()) + (o?.optString("version").orEmpty())
                        } finally {
                            conn.disconnect()
                        }
                    } catch (e: Exception) {
                        note = "连接失败"
                    }
                    val ms = (System.currentTimeMillis() - t0).toInt()
                    val host = runCatching { java.net.URI(base).host }.getOrNull().orEmpty()
                    val fam = if (host.isEmpty()) (false to false) else families(host)
                    list.add(DiagLine(base, diagLabel(base), ok, ms, ver, note, fam.first, fam.second))
                }
                list
            }
            lines = out
            val okCount = out.count { it.ok }
            val sb = StringBuilder()
            sb.append("连接诊断 ").append(SimpleDateFormat("yyyy-MM-dd HH:mm", Locale.CHINA).format(Date())).append("\n")
            sb.append("线路 ").append(okCount).append("/").append(out.size).append(" 可用\n")
            out.forEach { l ->
                val fam = (if (l.v6) "IPv6 " else "") + (if (l.v4) "IPv4" else "")
                sb.append(if (l.ok) "✓ " else "✗ ").append(l.name).append(" [").append(fam).append("] ")
                    .append(l.ms).append("ms  ").append(l.ver).append("  ").append(l.note).append("\n")
            }
            report = sb.toString()
            busy = false
        }
    }
    remember(Unit) { run(); Unit }

    LazyColumn(
        Modifier.fillMaxSize(),
        verticalArrangement = Arrangement.spacedBy(10.dp),
        contentPadding = androidx.compose.foundation.layout.PaddingValues(16.dp, 8.dp, 16.dp, 24.dp),
    ) {
        item {
            GlassCard(Modifier.fillMaxWidth()) {
                Column(Modifier.padding(14.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        Text("连接诊断", fontSize = 16.sp, fontWeight = FontWeight.Bold, color = Acc.Ink)
                        Spacer(Modifier.weight(1f))
                        if (busy) CircularProgressIndicator(Modifier.size(14.dp), strokeWidth = 2.dp, color = Acc.Brand)
                        Spacer(Modifier.width(8.dp))
                        Icon(
                            Icons.Filled.Refresh, null, tint = Acc.Brand,
                            modifier = Modifier.size(18.dp).clickable { run() },
                        )
                    }
                    Text(
                        "依次对每条线路请求 /api/ping，耗时包含 DNS 与 TLS。",
                        fontSize = 12.sp, color = Acc.Muted, lineHeight = 18.sp,
                    )
                }
            }
        }
        items(lines) { l ->
            GlassCard(Modifier.fillMaxWidth()) {
                Column(Modifier.padding(12.dp), verticalArrangement = Arrangement.spacedBy(3.dp)) {
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        Text(if (l.ok) "✓" else "✗", fontSize = 14.sp, color = if (l.ok) Acc.Ok else Acc.Danger)
                        Spacer(Modifier.width(6.dp))
                        Text(l.name, fontSize = 14.sp, fontWeight = FontWeight.Medium, color = Acc.Ink)
                        Spacer(Modifier.width(6.dp))
                        Tag("IPv6", if (l.v6) Acc.Brand else Acc.Muted2)
                        Tag("IPv4", if (l.v4) Acc.Brand else Acc.Muted2)
                        Spacer(Modifier.weight(1f))
                    }
                    Text(
                        "${l.ms} ms   ${l.ver}   ${l.note}",
                        fontSize = 11.sp, color = Acc.Muted2,
                    )
                }
            }
        }
        if (report.isNotEmpty()) {
            item {
                GlassCard(Modifier.fillMaxWidth()) {
                    Column(Modifier.padding(12.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
                        Text("诊断结果", fontSize = 13.sp, fontWeight = FontWeight.SemiBold, color = Acc.Ink)
                        Text(report, fontSize = 11.sp, color = Acc.Muted, lineHeight = 17.sp)
                        PrimaryButton("复制诊断结果") { copyText(ctx, report) }
                    }
                }
            }
        }
    }
}

// MARK: - 更新日志（GitHub 发布页：直连 → 反代兜底）

private class LogEntry(val id: String, val ver: String, val date: String, val items: List<String>)

@Composable
fun ChangelogScreen() {
    val scope = rememberCoroutineScope()
    var entries by remember { mutableStateOf(listOf<LogEntry>()) }
    var loading by remember { mutableStateOf(false) }
    var err by remember { mutableStateOf("") }

    fun load() {
        scope.launch {
            loading = true
            err = ""
            val res = withContext(Dispatchers.IO) {
                val sources = listOf(
                    "https://api.github.com/repos/Tuboboy/ACC-APP/releases?per_page=50",
                    "https://gh-proxy.com/https://api.github.com/repos/Tuboboy/ACC-APP/releases?per_page=50",
                    "https://ghproxy.net/https://api.github.com/repos/Tuboboy/ACC-APP/releases?per_page=50",
                )
                for (src in sources) {
                    try {
                        val conn = (java.net.URL(src).openConnection() as java.net.HttpURLConnection).apply {
                            connectTimeout = 8000
                            readTimeout = 8000
                            setRequestProperty("Accept", "application/json")
                            setRequestProperty("User-Agent", "AiChaCha/1.0.0")
                        }
                        try {
                            if (conn.responseCode >= 400) continue
                            val text = conn.inputStream.use { String(it.readBytes(), Charsets.UTF_8) }
                            val arr = org.json.JSONArray(text)
                            val list = ArrayList<LogEntry>()
                            for (i in 0 until arr.length()) {
                                val o = arr.optJSONObject(i) ?: continue
                                val tag = o.optString("tag_name")
                                val parsed = Updates.parseTag(tag, o.optString("name"))
                                val ver = if (parsed.second > 0) "${parsed.first}（build ${parsed.second}）" else parsed.first
                                val body = o.optString("body")
                                val items = body.split("\n").mapNotNull { raw ->
                                    var t = raw.trim()
                                    if (t.isEmpty() || t.startsWith("#")) return@mapNotNull null
                                    t = t.replace(Regex("^[-*•]\\s*"), "")
                                    t.ifBlank { null }
                                }
                                list.add(LogEntry(tag.ifEmpty { ver }, ver, dateOnly(o.optString("published_at")), items))
                            }
                            return@withContext list
                        } finally {
                            conn.disconnect()
                        }
                    } catch (_: Exception) {
                    }
                }
                null
            }
            loading = false
            if (res == null) {
                err = "更新日志获取失败，直连与反代均不可用，请稍后重试"
            } else {
                entries = res
                if (res.isEmpty()) err = "暂无发布记录"
            }
        }
    }
    remember(Unit) { load(); Unit }

    LazyColumn(
        Modifier.fillMaxSize(),
        verticalArrangement = Arrangement.spacedBy(10.dp),
        contentPadding = androidx.compose.foundation.layout.PaddingValues(16.dp, 8.dp, 16.dp, 24.dp),
    ) {
        item {
            GlassCard(Modifier.fillMaxWidth()) {
                Column(Modifier.padding(14.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) {
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        Text("更新日志", fontSize = 16.sp, fontWeight = FontWeight.Bold, color = Acc.Ink)
                        Spacer(Modifier.weight(1f))
                        if (loading) CircularProgressIndicator(Modifier.size(14.dp), strokeWidth = 2.dp, color = Acc.Brand)
                        Spacer(Modifier.width(8.dp))
                        Icon(
                            Icons.Filled.Refresh, null, tint = Acc.Brand,
                            modifier = Modifier.size(18.dp).clickable { load() },
                        )
                    }
                    Text("与 GitHub 发布页同步，直连不通时自动走反代。", fontSize = 12.sp, color = Acc.Muted)
                    if (err.isNotEmpty()) Text(err, fontSize = 12.sp, color = Acc.Danger, lineHeight = 18.sp)
                }
            }
        }
        items(entries) { e ->
            GlassCard(Modifier.fillMaxWidth()) {
                Column(Modifier.padding(12.dp), verticalArrangement = Arrangement.spacedBy(4.dp)) {
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        Text("v" + e.ver, fontSize = 13.sp, fontWeight = FontWeight.SemiBold, color = Acc.Ink)
                        Spacer(Modifier.weight(1f))
                        Text(e.date, fontSize = 11.sp, color = Acc.Muted2)
                    }
                    e.items.forEach { line ->
                        Row(verticalAlignment = Alignment.Top) {
                            Text("·", fontSize = 13.sp, color = Acc.Muted2)
                            Spacer(Modifier.width(5.dp))
                            Text(line, fontSize = 12.sp, color = Acc.Ink, lineHeight = 18.sp)
                        }
                    }
                }
            }
        }
    }
}

private fun dateOnly(iso: String): String {
    if (iso.length < 10) return ""
    return iso.substring(0, 10)
}

// MARK: - 操作日志

@Composable
fun OpLogScreen() {
    val scope = rememberCoroutineScope()
    var rows by remember { mutableStateOf(listOf<JSONObject>()) }
    var err by remember { mutableStateOf("") }
    var loading by remember { mutableStateOf(false) }

    fun load() {
        scope.launch {
            loading = true
            err = ""
            val r = withContext(Dispatchers.IO) { AdminApi.call("/api/oplog") }
            loading = false
            if (!r.ok) {
                err = r.msg
                return@launch
            }
            val list = ArrayList<JSONObject>()
            val o = r.obj ?: JSONObject()
            var pushed = false
            for (key in listOf("rows", "logs", "items", "list")) {
                val arr = o.optJSONArray(key)
                if (arr != null) {
                    for (i in 0 until arr.length()) arr.optJSONObject(i)?.let { list.add(it) }
                    pushed = true
                }
            }
            if (!pushed) {
                // 有些版本按 key 分组返回：{"data": {"2024-01-01": [ ... ]}}
                val d = o.optJSONObject("data")
                if (d != null) {
                    for (k in d.keys()) {
                        val arr = d.optJSONArray(k) ?: continue
                        for (i in 0 until arr.length()) arr.optJSONObject(i)?.let { list.add(it) }
                    }
                }
            }
            rows = list
            if (list.isEmpty()) err = "暂无操作记录"
        }
    }
    remember(Unit) { load(); Unit }

    LazyColumn(
        Modifier.fillMaxSize(),
        verticalArrangement = Arrangement.spacedBy(10.dp),
        contentPadding = androidx.compose.foundation.layout.PaddingValues(16.dp, 8.dp, 16.dp, 24.dp),
    ) {
        item {
            GlassCard(Modifier.fillMaxWidth()) {
                Column(Modifier.padding(14.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) {
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        Text("操作日志", fontSize = 16.sp, fontWeight = FontWeight.Bold, color = Acc.Ink)
                        Spacer(Modifier.weight(1f))
                        if (loading) CircularProgressIndicator(Modifier.size(14.dp), strokeWidth = 2.dp, color = Acc.Brand)
                        Spacer(Modifier.width(8.dp))
                        Icon(
                            Icons.Filled.Refresh, null, tint = Acc.Brand,
                            modifier = Modifier.size(18.dp).clickable { load() },
                        )
                    }
                    if (err.isNotEmpty()) Text(err, fontSize = 12.sp, color = Acc.Danger, lineHeight = 18.sp)
                }
            }
        }
        items(rows) { d ->
            GlassCard(Modifier.fillMaxWidth()) {
                Column(Modifier.padding(12.dp), verticalArrangement = Arrangement.spacedBy(3.dp)) {
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        Text(
                            d.optString("name").ifEmpty { d.optString("user").ifEmpty { "—" } },
                            fontSize = 13.sp, fontWeight = FontWeight.Medium, color = Acc.Ink,
                        )
                        Spacer(Modifier.weight(1f))
                        Text(
                            com.acc.tb.ui.admin.TempGen.timeText(d.optDouble("ts", 0.0)),
                            fontSize = 11.sp, color = Acc.Muted2,
                        )
                    }
                    val act = d.optString("act").ifEmpty { d.optString("action") }
                    if (act.isNotEmpty()) Text(act, fontSize = 12.sp, color = Acc.Ink, lineHeight = 18.sp)
                    val extra = listOf(d.optString("ip"), d.optString("path"), d.optString("mod"))
                        .filter { it.isNotEmpty() }.joinToString("  ")
                    if (extra.isNotEmpty()) Text(extra, fontSize = 11.sp, color = Acc.Muted2)
                }
            }
        }
    }
}

// MARK: - 留言板

private class Comment(
    val cid: String,
    val text: String,
    val name: String,
    val role: String,
    val ts: Double,
    val del: String,
    val mine: Boolean,
    val pid: String,
    val source: String,
    val children: List<Comment>,
)

private class Post(
    val id: String,
    val text: String,
    val name: String,
    val role: String,
    val ts: Double,
    val del: String,
    val mine: Boolean,
    val source: String,
    val comments: List<Comment>,
)

@Composable
fun BoardScreen() {
    val ctx = LocalContext.current
    val scope = rememberCoroutineScope()
    var posts by remember { mutableStateOf(listOf<Post>()) }
    var meRole by remember { mutableStateOf("") }
    var meName by remember { mutableStateOf("") }
    var text by remember { mutableStateOf("") }
    var err by remember { mutableStateOf("") }
    var loading by remember { mutableStateOf(false) }
    var sending by remember { mutableStateOf(false) }
    var replyTo by remember { mutableStateOf<Pair<String, String>?>(null) }   // postId to cid
    var replyText by remember { mutableStateOf("") }
    var replyErr by remember { mutableStateOf("") }
    var editTarget by remember { mutableStateOf<Triple<String, String, String>?>(null) } // postId, cid, text
    var confirm by remember { mutableStateOf<Triple<String, String, String>?>(null) }  // action, postId, cid
    val isAdmin = meRole == "admin"

    fun parseComment(d: JSONObject): Comment = Comment(
        cid = d.optString("cid").ifEmpty { d.optString("id") },
        text = d.optString("text"),
        name = d.optString("name"),
        role = d.optString("role"),
        ts = d.optDouble("ts", 0.0),
        del = d.optString("del"),
        mine = d.optBoolean("mine"),
        pid = d.optString("pid"),
        source = listOf(d.optString("source"), d.optString("device")).filter { it.isNotEmpty() }.joinToString(" · "),
        children = run {
            val arr = d.optJSONArray("comments") ?: return@run emptyList()
            (0 until arr.length()).mapNotNull { i -> arr.optJSONObject(i)?.let { parseComment(it) } }
        },
    )

    fun parseList(items: org.json.JSONArray?) {
        if (items == null) return
        val list = ArrayList<Post>()
        for (i in 0 until items.length()) {
            val d = items.optJSONObject(i) ?: continue
            val arr = d.optJSONArray("comments")
            list.add(
                Post(
                    id = d.optString("id"),
                    text = d.optString("text"),
                    name = d.optString("name"),
                    role = d.optString("role"),
                    ts = d.optDouble("ts", 0.0),
                    del = d.optString("del"),
                    mine = d.optBoolean("mine"),
                    source = listOf(d.optString("source"), d.optString("device"))
                        .filter { it.isNotEmpty() }.joinToString(" · "),
                    comments = (0 until (arr?.length() ?: 0)).mapNotNull { k ->
                        arr?.optJSONObject(k)?.let { parseComment(it) }
                    },
                )
            )
        }
        posts = list
    }

    fun load() {
        scope.launch {
            loading = true
            val r = withContext(Dispatchers.IO) { ReportPack.request("/api/board", "GET", null, siteFirst = true) }
            loading = false
            val (code, obj, e) = r
            if (code != 200 || obj == null) {
                err = "读取留言失败（HTTP $code）" + if (e.isNotEmpty()) "：$e" else ""
                return@launch
            }
            err = ""
            parseList(obj.optJSONArray("items"))
            obj.optJSONObject("me")?.let {
                meRole = it.optString("role")
                meName = it.optString("name")
            }
        }
    }
    remember(Unit) { load(); Unit }

    fun post(payload: JSONObject, onOk: () -> Unit) {
        scope.launch {
            sending = true
            err = ""
            val r = withContext(Dispatchers.IO) { ReportPack.request("/api/board", "POST", payload, siteFirst = true) }
            sending = false
            val (code, obj, _) = r
            val ok = (obj?.optBoolean("ok") ?: (code == 200))
            if (code != 200 || !ok) {
                val raw = obj?.optString("error").orEmpty()
                err = when (raw) {
                    "forbidden" -> "没有权限操作这条内容"
                    "empty" -> "内容不能为空"
                    else -> if (raw.isEmpty()) "操作失败（HTTP $code）" else raw
                }
                return@launch
            }
            obj?.optJSONArray("items")?.let { parseList(it) }
            onOk()
            load()
        }
    }

    fun src(p: JSONObject) {
        p.put("source", "Android")
        p.put("device", Build.MANUFACTURER + " " + Build.MODEL)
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
                        Text("留言板", fontSize = 16.sp, fontWeight = FontWeight.Bold, color = Acc.Ink)
                        Spacer(Modifier.weight(1f))
                        if (loading) CircularProgressIndicator(Modifier.size(14.dp), strokeWidth = 2.dp, color = Acc.Brand)
                        Spacer(Modifier.width(8.dp))
                        Icon(
                            Icons.Filled.Refresh, null, tint = Acc.Brand,
                            modifier = Modifier.size(18.dp).clickable { load() },
                        )
                    }
                    Text(
                        "留言与回复直接写入站点，管理账号可删除与彻底删除。",
                        fontSize = 12.sp, color = Acc.Muted, lineHeight = 18.sp,
                    )
                    if (err.isNotEmpty()) Text(err, fontSize = 12.sp, color = Acc.Danger, lineHeight = 18.sp)
                    AccComposer(
                        value = text,
                        onChange = { text = it },
                        placeholder = "写一条留言…",
                        sending = sending,
                        sendLabel = "发布",
                        onSend = {
                            val payload = JSONObject().apply { put("action", "add"); put("text", text.trim()) }
                            src(payload)
                            post(payload) {
                                text = ""
                                ToastShim.show(ctx, "留言已发布")
                            }
                        },
                    )
                }
            }
        }

        items(posts) { p ->
            GlassCard(Modifier.fillMaxWidth()) {
                Column(Modifier.padding(12.dp), verticalArrangement = Arrangement.spacedBy(5.dp)) {
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        Text(p.name.ifEmpty { "匿名" }, fontSize = 13.sp, fontWeight = FontWeight.Medium, color = Acc.Ink)
                        if (p.role.isNotEmpty()) {
                            Tag(roleText(p.role), if (p.role == "admin") Acc.Brand else Acc.Muted2)
                        }
                        Spacer(Modifier.weight(1f))
                        Text(timeText(p.ts), fontSize = 11.sp, color = Acc.Muted2)
                    }
                    Text(
                        if (p.del.isEmpty()) p.text else (if (isAdmin) p.text else "（内容已删除）"),
                        fontSize = 13.sp, color = Acc.Ink, lineHeight = 20.sp,
                    )
                    if (p.source.isNotEmpty()) Text(p.source, fontSize = 10.sp, color = Acc.Muted2)
                    Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                        MiniAction("回复") { replyTo = p.id to ""; replyText = ""; replyErr = "" }
                        if (p.mine) MiniAction("编辑") { editTarget = Triple(p.id, "", p.text) }
                        if (p.mine || isAdmin) MiniAction("删除", danger = true) { confirm = Triple("del", p.id, "") }
                        if (p.del.isNotEmpty() && isAdmin) {
                            MiniAction("彻底删除", danger = true) { confirm = Triple("purge", p.id, "") }
                        }
                    }
                    if (p.comments.isNotEmpty()) {
                        Divider(color = Acc.Border)
                        p.comments.forEach { c ->
                            CommentBlock(
                                c = c,
                                depth = 0,
                                isAdmin = isAdmin,
                                onReply = { cid, _ -> replyTo = p.id to cid; replyText = ""; replyErr = "" },
                                onEdit = { cid, t -> editTarget = Triple(p.id, cid, t) },
                                onDelete = { act, cid -> confirm = Triple(act, p.id, cid) },
                            )
                        }
                    }
                }
            }
        }
        item { Spacer(Modifier.height(8.dp)) }
    }

    replyTo?.let { (postId, cid) ->
        AccSheetDialog(
            onDismissRequest = { replyTo = null },
            title = { Text(if (cid.isEmpty()) "回复留言" else "回复这条评论", fontSize = 15.sp, color = Acc.Ink) },
            text = {
                Column(verticalArrangement = Arrangement.spacedBy(6.dp)) {
                    AccComposer(
                        value = replyText,
                        onChange = { replyText = it; replyErr = "" },
                        placeholder = "写下你的回复…",
                        minHeight = 84,
                        showSend = false,
                        onSend = {},
                    )
                    if (replyErr.isNotEmpty()) Text(replyErr, fontSize = 12.sp, color = Acc.Danger)
                }
            },
            confirmButton = {
                TextButton(onClick = {
                    val t = replyText.trim()
                    if (t.isEmpty()) {
                        replyErr = "回复内容不能为空"
                        return@TextButton
                    }
                    val payload = JSONObject().apply {
                        put("action", "addc"); put("id", postId); put("pid", cid); put("text", t)
                    }
                    src(payload)
                    replyTo = null
                    post(payload) { ToastShim.show(ctx, "回复已发送") }
                }) { Text("发送", color = Acc.Brand) }
            },
            dismissButton = { TextButton(onClick = { replyTo = null }) { Text("取消", color = Acc.Muted) } },
        )
    }

    editTarget?.let { (postId, cid, old) ->
        var t by remember { mutableStateOf(old) }
        AccSheetDialog(
            onDismissRequest = { editTarget = null },
            title = { Text("编辑内容", fontSize = 15.sp, color = Acc.Ink) },
            text = {
                AccComposer(
                    value = t,
                    onChange = { t = it },
                    placeholder = "修改内容…",
                    minHeight = 84,
                    showSend = false,
                    onSend = {},
                )
            },
            confirmButton = {
                TextButton(onClick = {
                    if (t.trim().isEmpty()) return@TextButton
                    val payload = JSONObject().apply {
                        put("action", if (cid.isEmpty()) "edit" else "editc")
                        put("id", postId)
                        if (cid.isNotEmpty()) put("cid", cid)
                        put("text", t.trim())
                    }
                    editTarget = null
                    post(payload) { ToastShim.show(ctx, "已保存") }
                }) { Text("保存", color = Acc.Brand) }
            },
            dismissButton = { TextButton(onClick = { editTarget = null }) { Text("取消", color = Acc.Muted) } },
        )
    }

    confirm?.let { (act, postId, cid) ->
        AccSheetDialog(
            onDismissRequest = { confirm = null },
            title = { Text(if (act == "purge") "彻底删除" else "删除留言", fontSize = 15.sp, color = Acc.Ink) },
            text = {
                Text(
                    if (act == "purge") "将从服务器永久移除，且无法恢复。确定继续？"
                    else if (cid.isEmpty()) "确定删除这条留言（含其下回复）？" else "确定删除这条回复？",
                    fontSize = 13.sp, color = Acc.Muted, lineHeight = 20.sp,
                )
            },
            confirmButton = {
                TextButton(onClick = {
                    confirm = null
                    val payload = JSONObject().apply {
                        put(
                            "action",
                            when (act) {
                                "purge" -> if (cid.isEmpty()) "purge" else "purgec"
                                else -> if (cid.isEmpty()) "del" else "delc"
                            },
                        )
                        put("id", postId)
                        if (cid.isNotEmpty()) put("cid", cid)
                    }
                    post(payload) { ToastShim.show(ctx, "已处理") }
                }) { Text("确定", color = Acc.Danger) }
            },
            dismissButton = { TextButton(onClick = { confirm = null }) { Text("取消", color = Acc.Muted) } },
        )
    }
}

@Composable
private fun CommentBlock(
    c: Comment,
    depth: Int,
    isAdmin: Boolean,
    onReply: (String, String) -> Unit,
    onEdit: (String, String) -> Unit,
    onDelete: (String, String) -> Unit,
) {
    Column(
        Modifier
            .fillMaxWidth()
            .padding(start = (depth * 12).dp, top = 4.dp),
        verticalArrangement = Arrangement.spacedBy(2.dp),
    ) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            Text(c.name.ifEmpty { "匿名" }, fontSize = 12.sp, fontWeight = FontWeight.Medium, color = Acc.Ink)
            if (c.role.isNotEmpty()) Tag(roleText(c.role), if (c.role == "admin") Acc.Brand else Acc.Muted2)
            Spacer(Modifier.weight(1f))
            Text(timeText(c.ts), fontSize = 10.sp, color = Acc.Muted2)
        }
        Text(
            if (c.del.isEmpty()) c.text else (if (isAdmin) c.text else "（内容已删除）"),
            fontSize = 12.sp, color = Acc.Ink, lineHeight = 18.sp,
        )
        if (c.source.isNotEmpty()) Text(c.source, fontSize = 10.sp, color = Acc.Muted2)
        Row(horizontalArrangement = Arrangement.spacedBy(6.dp)) {
            MiniAction("回复") { onReply(c.cid, c.text) }
            if (c.mine) MiniAction("编辑") { onEdit(c.cid, c.text) }
            if (c.mine || isAdmin) MiniAction("删除", danger = true) { onDelete("del", c.cid) }
            if (c.del.isNotEmpty() && isAdmin) MiniAction("彻底删除", danger = true) { onDelete("purge", c.cid) }
        }
        c.children.forEach { sub -> CommentBlock(sub, depth + 1, isAdmin, onReply, onEdit, onDelete) }
    }
}

private fun roleText(r: String): String = when (r) {
    "admin" -> "管理员"
    "temp" -> "临时用户"
    else -> "普通用户"
}

private fun timeText(ts: Double): String =
    if (ts <= 0) "" else SimpleDateFormat("M-d HH:mm", Locale.CHINA).format(Date(ts.toLong()))

private object ToastShim {
    fun show(ctx: android.content.Context, t: String) {
        android.widget.Toast.makeText(ctx, t, android.widget.Toast.LENGTH_SHORT).show()
    }
}

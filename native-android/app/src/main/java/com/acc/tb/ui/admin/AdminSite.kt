package com.acc.tb.ui.admin

import android.widget.Toast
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
import androidx.compose.material3.Switch
import androidx.compose.material3.Text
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
import com.acc.tb.data.AccCat
import com.acc.tb.data.FileStore
import com.acc.tb.net.AdminApi
import com.acc.tb.ui.Acc
import com.acc.tb.ui.AccLabeledField
import com.acc.tb.ui.AccTextArea
import com.acc.tb.ui.GlassCard
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import org.json.JSONObject
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale

// MARK: - 公告管理（GET/POST /api/notice）

@Composable
fun NoticeAdminScreen() {
    val ctx = LocalContext.current
    val scope = rememberCoroutineScope()
    var label by remember { mutableStateOf("") }
    var text by remember { mutableStateOf("") }
    var foot by remember { mutableStateOf("") }
    // 站点把 foot 存成结构化对象时，原样保留，避免未编辑就覆盖
    var footObj by remember { mutableStateOf<JSONObject?>(null) }
    var enabled by remember { mutableStateOf(false) }
    var style by remember { mutableStateOf("info") }
    var ts by remember { mutableStateOf(0.0) }
    var busy by remember { mutableStateOf(false) }
    var msg by remember { mutableStateOf("") }

    fun load() {
        scope.launch {
            busy = true
            msg = ""
            val r = withContext(Dispatchers.IO) { AdminApi.call("/api/notice") }
            busy = false
            if (!r.ok) {
                msg = r.msg
                return@launch
            }
            val n = r.obj?.optJSONObject("notice") ?: JSONObject()
            label = n.optString("label")
            text = n.optString("text")
            when (val f = n.opt("foot")) {
                is JSONObject -> { footObj = f; foot = f.optString("text") }
                is String -> { footObj = null; foot = f }
                else -> { footObj = null; foot = "" }
            }
            enabled = n.optBoolean("enabled")
            style = n.optString("style", "info")
            ts = n.optDouble("ts", 0.0)
        }
    }
    remember(Unit) { load(); Unit }

    fun save() {
        if (!AdminApi.isVerified) {
            msg = "未取到登录凭据，请重新登录（需勾选记住密码）"
            return
        }
        scope.launch {
            busy = true
            msg = ""
            val notice = JSONObject().apply {
                put("label", label)
                put("text", text)
                val keep = footObj?.takeIf { foot == it.optString("text") }
                put("foot", keep ?: foot)
                put("enabled", enabled)
                put("style", style)
            }
            val body = JSONObject().apply {
                put("admName", AdminApi.adminName)
                put("admPwd", AdminApi.adminPwd)
                put("notice", notice)
            }
            val r = withContext(Dispatchers.IO) { AdminApi.call("/api/notice", "POST", body) }
            busy = false
            if (!r.ok) {
                msg = r.msg
            } else {
                Toast.makeText(ctx, "公告已保存", Toast.LENGTH_SHORT).show()
                load()
            }
        }
    }

    Column(
        Modifier.fillMaxSize().padding(16.dp),
        verticalArrangement = Arrangement.spacedBy(10.dp),
    ) {
        GlassCard(Modifier.fillMaxWidth()) {
            Column(Modifier.padding(14.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
                Row(verticalAlignment = Alignment.CenterVertically) {
                    Text("公告管理", fontSize = 16.sp, fontWeight = FontWeight.Bold, color = Acc.Ink)
                    Spacer(Modifier.weight(1f))
                    if (busy) CircularProgressIndicator(Modifier.size(14.dp), strokeWidth = 2.dp, color = Acc.Brand)
                    Spacer(Modifier.width(8.dp))
                    Icon(
                        Icons.Filled.Refresh, null, tint = Acc.Brand,
                        modifier = Modifier.size(18.dp).clickable { load() },
                    )
                }
                Row(verticalAlignment = Alignment.CenterVertically) {
                    Text("启用公告", fontSize = 13.sp, color = Acc.Ink)
                    Spacer(Modifier.weight(1f))
                    Switch(checked = enabled, onCheckedChange = { enabled = it })
                }
                AccLabeledField("标题", label, { label = it }, placeholder = "公告标题", labelWidth = 62)
                AccLabeledField("底部说明", foot, { foot = it }, placeholder = "留空则不显示", labelWidth = 62)
                Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    listOf("info" to "信息", "warn" to "提醒", "danger" to "重要").forEach { (k, t) ->
                        Chip(t, style == k) { style = k }
                    }
                }
                AccTextArea(
                    text, { text = it }, placeholder = "公告正文",
                    modifier = Modifier.fillMaxWidth().height(180.dp),
                )
                if (ts > 0) Text("上次保存：" + TempGen.timeText(ts), fontSize = 11.sp, color = Acc.Muted2)
                if (msg.isNotEmpty()) Text(msg, fontSize = 12.sp, color = Acc.Danger, lineHeight = 18.sp)
                PrimaryButton(if (busy) "正在保存…" else "保存公告", enabled = !busy) { save() }
            }
        }
    }
}

// MARK: - 站点文件管理（/api/reports?user= 、 /api/srcs?user=）

class SiteRecord(
    val id: String = "",
    val name: String = "",
    val ts: Double = 0.0,
    val size: Double = 0.0,
    val user: String = "",
) {
    val dateText: String
        get() {
            if (ts <= 0) return "—"
            val ms = if (ts > 100000000000) ts else ts * 1000
            return SimpleDateFormat("MM-dd HH:mm", Locale.CHINA).format(Date(ms.toLong()))
        }
    val sizeText: String
        get() = when {
            size <= 0 -> ""
            size < 1024 * 1024 -> String.format(Locale.US, "%.0f KB", size / 1024)
            else -> String.format(Locale.US, "%.1f MB", size / 1024 / 1024)
        }

    companion object {
        fun list(arr: org.json.JSONArray?): List<SiteRecord> {
            if (arr == null) return emptyList()
            return (0 until arr.length()).mapNotNull { i ->
                val d = arr.optJSONObject(i) ?: return@mapNotNull null
                SiteRecord(
                    id = d.optString("id"),
                    name = d.optString("name").ifEmpty { d.optString("file") }.ifEmpty { "—" },
                    ts = d.optDouble("ts", 0.0),
                    size = d.optDouble("size", 0.0),
                    user = d.optString("user"),
                )
            }
        }
    }
}

@Composable
fun SiteFilesScreen(user: String) {
    val ctx = LocalContext.current
    val scope = rememberCoroutineScope()
    var reports by remember { mutableStateOf(listOf<SiteRecord>()) }
    var srcs by remember { mutableStateOf(listOf<SiteRecord>()) }
    var busy by remember { mutableStateOf(false) }
    var msg by remember { mutableStateOf("") }
    val who = user.ifBlank { AdminApi.adminName }

    fun load() {
        if (who.isEmpty() || !AdminApi.isVerified) {
            msg = "未取到登录凭据，请重新登录（需勾选记住密码）"
            return
        }
        scope.launch {
            busy = true
            msg = ""
            val pair = withContext(Dispatchers.IO) {
                val r = AdminApi.call("/api/reports?user=" + android.net.Uri.encode(who))
                val s = AdminApi.call("/api/srcs?user=" + android.net.Uri.encode(who))
                Triple(
                    r,
                    s,
                    if (!r.ok) r.msg else if (!s.ok) s.msg else "",
                )
            }
            val (r, s, err) = pair
            busy = false
            if (err.isNotEmpty()) msg = err
            reports = SiteRecord.list(r.obj?.optJSONArray("records"))
            srcs = SiteRecord.list(s.obj?.optJSONArray("items") ?: s.obj?.optJSONArray("records"))
        }
    }
    remember(who) { load(); Unit }

    fun download(rec: SiteRecord) {
        if (rec.id.isEmpty()) return
        scope.launch {
            busy = true
            val data = withContext(Dispatchers.IO) {
                val tmp = AdminApi.lines.first()
                val url = java.net.URL(tmp + "/api/reports/file?id=" + android.net.Uri.encode(rec.id))
                val conn = (url.openConnection() as java.net.HttpURLConnection).apply {
                    connectTimeout = 30000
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
                    if (conn.responseCode >= 400) null
                    else conn.inputStream.use { it.readBytes() }
                } catch (e: Exception) {
                    null
                } finally {
                    conn.disconnect()
                }
            }
            busy = false
            if (data == null || data.isEmpty()) {
                msg = "下载失败：${rec.name}"
                return@launch
            }
            val safe = rec.name.replace("/", "_")
            val saved = FileStore.save(ctx, data, safe, AccCat.Reports)
            Toast.makeText(
                ctx,
                if (saved != null) "已存到文件管理 · 报告（$safe）" else "保存失败，请检查可用空间",
                Toast.LENGTH_SHORT,
            ).show()
        }
    }

    LazyColumn(
        Modifier.fillMaxSize(),
        verticalArrangement = Arrangement.spacedBy(10.dp),
        contentPadding = androidx.compose.foundation.layout.PaddingValues(16.dp, 8.dp, 16.dp, 24.dp),
    ) {
        item {
            GlassCard(Modifier.fillMaxWidth()) {
                Column(Modifier.padding(14.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) {
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        Text("站点文件 · $who", fontSize = 16.sp, fontWeight = FontWeight.Bold, color = Acc.Ink)
                        Spacer(Modifier.weight(1f))
                        if (busy) CircularProgressIndicator(Modifier.size(14.dp), strokeWidth = 2.dp, color = Acc.Brand)
                        Spacer(Modifier.width(8.dp))
                        Icon(
                            Icons.Filled.Refresh, null, tint = Acc.Brand,
                            modifier = Modifier.size(18.dp).clickable { load() },
                        )
                    }
                    Text(
                        "报告存档点一下下载到本机「文件管理 · 报告」，附表存档只做浏览。",
                        fontSize = 12.sp, color = Acc.Muted, lineHeight = 18.sp,
                    )
                    if (msg.isNotEmpty()) Text(msg, fontSize = 12.sp, color = Acc.Danger, lineHeight = 18.sp)
                }
            }
        }
        item {
            Text("报告存档（${reports.size}）", fontSize = 13.sp, fontWeight = FontWeight.SemiBold, color = Acc.Ink)
        }
        items(reports) { r ->
            GlassCard(Modifier.fillMaxWidth()) {
                Column(
                    Modifier.fillMaxWidth().clickable { download(r) }.padding(12.dp),
                    verticalArrangement = Arrangement.spacedBy(3.dp),
                ) {
                    Text(r.name, fontSize = 14.sp, color = Acc.Ink, maxLines = 1, overflow = TextOverflow.Ellipsis)
                    Text(
                        listOf(r.dateText, r.sizeText, "点一下下载").filter { it.isNotBlank() }.joinToString("  "),
                        fontSize = 11.sp, color = Acc.Muted2,
                    )
                }
            }
        }
        item {
            Spacer(Modifier.height(4.dp))
            Text("附表存档（${srcs.size}）", fontSize = 13.sp, fontWeight = FontWeight.SemiBold, color = Acc.Ink)
        }
        items(srcs) { r ->
            GlassCard(Modifier.fillMaxWidth()) {
                Column(Modifier.padding(12.dp), verticalArrangement = Arrangement.spacedBy(3.dp)) {
                    Text(r.name, fontSize = 14.sp, color = Acc.Ink, maxLines = 1, overflow = TextOverflow.Ellipsis)
                    Text(
                        listOf(r.dateText, r.sizeText).filter { it.isNotBlank() }.joinToString("  "),
                        fontSize = 11.sp, color = Acc.Muted2,
                    )
                }
            }
        }
        item { Spacer(Modifier.height(8.dp)) }
    }
}

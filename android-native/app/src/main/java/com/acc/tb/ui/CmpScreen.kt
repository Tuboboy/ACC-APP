package com.acc.tb.ui

import android.util.Base64
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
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
import androidx.compose.ui.window.Dialog
import com.acc.tb.chk.ChkCenter
import com.acc.tb.data.AccCat
import com.acc.tb.data.FileStore
import com.acc.tb.web.ChkStore
import com.acc.tb.web.WebSession
import org.json.JSONArray
import org.json.JSONObject

private class CmpIssue(val no: String, val cat: String, val place: String, val text: String, val bad: Boolean)

/**
 * 报告核对：按 iOS CmpView 结构逐块排（headCard → 提示条 → 忙卡 → 结果卡 → 引导卡），
 * 选文件走 App 内文件弹层（含「附表核查历史 · 仅通过」与「从『文件』App 选择」）。
 * 判定沿用站点同源页面的核对引擎（#cmpDocInput / #cmpRun / #cmpTable）。
 */
@Composable
fun CmpScreen(session: WebSession, top: @Composable () -> Unit = {}) {
    val ctx = LocalContext.current
    var docName by remember { mutableStateOf("") }
    var xlsName by remember { mutableStateOf("") }
    var bothReady by remember { mutableStateOf(false) }
    var busy by remember { mutableIntStateOf(0) }        // 0 空闲 / 1 载入 / 2 对比或导出
    var status by remember { mutableStateOf("") }
    var err by remember { mutableStateOf("") }
    var toast by remember { mutableStateOf("") }
    var summary by remember { mutableStateOf("") }
    var issues by remember { mutableStateOf(listOf<CmpIssue>()) }
    var codes by remember { mutableIntStateOf(0) }
    var compared by remember { mutableIntStateOf(0) }
    var sheetKind by remember { mutableStateOf("") }      // "" / doc / xls

    fun tip(t: String) {
        toast = t
        err = ""
    }

    fun pick(kind: String, name: String, bytes: ByteArray) {
        busy = 1
        status = if (kind == "doc") "正在载入报告正文…" else "正在载入报告附表…"
        err = ""
        toast = ""
        val b64 = Base64.encodeToString(bytes, Base64.NO_WRAP)
        val code = """
            function sleep(ms) { return new Promise(function (r) { setTimeout(r, ms); }); }
            var id = ${JSONObject.quote(if (kind == "doc") "cmpDocInput" else "cmpXlsInput")};
            var inp = document.getElementById(id);
            if (!inp) { return { ok: false, msg: '页面还没准备好' }; }
            var bin = atob(${JSONObject.quote(b64)});
            var u8 = new Uint8Array(bin.length);
            for (var i = 0; i < bin.length; i++) { u8[i] = bin.charCodeAt(i); }
            var mime = ${JSONObject.quote(if (kind == "doc") "application/vnd.openxmlformats-officedocument.wordprocessingml.document" else "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet")};
            var f = new File([u8], ${JSONObject.quote(name)}, { type: mime });
            var dt = new DataTransfer();
            dt.items.add(f);
            var nameEl = document.getElementById(${JSONObject.quote(if (kind == "doc") "cmpDocName" else "cmpXlsName")});
            var before = nameEl ? String(nameEl.textContent || '') : '';
            inp.files = dt.files;
            inp.dispatchEvent(new Event('change', { bubbles: true }));
            for (var k = 0; k < 24; k++) {
              await sleep(250);
              var now = nameEl ? String(nameEl.textContent || '') : '';
              if (now && now !== before) { break; }
              var b = document.getElementById('cmpRun');
              if (b && !b.disabled) { break; }
            }
            var el = function (x) { return document.getElementById(x) || {}; };
            return {
              ok: true,
              doc: String(el('cmpDocName').textContent || ''),
              xls: String(el('cmpXlsName').textContent || ''),
              canRun: !!(document.getElementById('cmpRun') && !document.getElementById('cmpRun').disabled)
            };
        """.trimIndent()
        session.eval(code) { raw ->
            busy = 0
            status = ""
            val o = runCatching { JSONObject(raw ?: "{}") }.getOrNull()
            if (o == null || !o.optBoolean("ok")) {
                err = o?.optString("msg").orEmpty().ifEmpty { "文件读取失败" }
                return@eval
            }
            docName = o.optString("doc", docName)
            xlsName = o.optString("xls", xlsName)
            bothReady = o.optBoolean("canRun")
            val loadedDoc = docName.isNotEmpty()
            val loadedXls = xlsName.isNotEmpty()
            when {
                bothReady -> tip("报告正文、报告附表都已载入，点「开始对比」")
                kind == "doc" && loadedDoc -> tip("报告正文已载入，请选择报告附表")
                kind == "xls" && loadedXls -> tip("报告附表已载入，请选择报告正文")
                else -> err = "这一侧还没载入成功，请确认文件格式（正文 .docx / 附表 .xlsx）"
            }
        }
    }

    fun runCompare() {
        if (busy != 0) return
        busy = 2
        status = "正在比对正文与附表…"
        err = ""
        toast = ""
        val code = """
            function sleep(ms) { return new Promise(function (r) { setTimeout(r, ms); }); }
            var btn = document.getElementById('cmpRun');
            if (!btn) { return { ok: false, msg: '页面还没准备好' }; }
            if (btn.disabled) { return { ok: false, msg: '报告正文或附表还没上传' }; }
            btn.click();
            var sum = '';
            for (var i = 0; i < 120; i++) {
              await sleep(250);
              var s = ((document.getElementById('cmpSummary') || {}).textContent || '');
              if (s.indexOf('对比完成') >= 0 && !btn.disabled) { sum = s; break; }
              if (s.indexOf('对比完成') >= 0) { sum = s; }
            }
            var rows = [];
            var trs = document.querySelectorAll('#cmpTable tbody tr');
            for (var j = 0; j < trs.length; j++) {
              var tds = trs[j].querySelectorAll('td');
              if (tds.length < 4) { continue; }
              rows.push({
                no: String(tds[0].textContent || '').trim(),
                cat: String(tds[1].textContent || '').trim(),
                place: String(tds[2].textContent || '').trim(),
                text: String(tds[3].textContent || '').trim(),
                bad: String(trs[j].className || '').indexOf('rowfail') >= 0
              });
            }
            return { ok: true, sum: sum, rows: rows };
        """.trimIndent()
        session.eval(code) { raw ->
            busy = 0
            status = ""
            val o = runCatching { JSONObject(raw ?: "{}") }.getOrNull()
            if (o == null || !o.optBoolean("ok")) {
                err = o?.optString("msg").orEmpty().ifEmpty { "对比失败，请重试" }
                return@eval
            }
            val s = o.optString("sum")
            val arr = o.optJSONArray("rows") ?: JSONArray()
            val list = ArrayList<CmpIssue>()
            for (i in 0 until arr.length()) {
                val x = arr.optJSONObject(i) ?: continue
                list.add(
                    CmpIssue(
                        no = x.optString("no"),
                        cat = x.optString("cat"),
                        place = x.optString("place"),
                        text = x.optString("text"),
                        bad = x.optBoolean("bad"),
                    )
                )
            }
            issues = list
            summary = s
            codes = Regex("附表项目\\s*(\\d+)").find(s)?.groupValues?.get(1)?.toIntOrNull() ?: codes
            compared = Regex("比对\\s*(\\d+)").find(s)?.groupValues?.get(1)?.toIntOrNull() ?: compared
            if (s.isEmpty()) err = "没有取到对比结论，可以点「网页版」用原页面再试一次"
            else tip("对比完成，结果已生成")
        }
    }

    fun exportWord() {
        if (summary.isEmpty() || busy != 0) return
        busy = 2
        status = "正在导出核对结论…"
        val code = """
            function sleep(ms) { return new Promise(function (r) { setTimeout(r, ms); }); }
            var btn = document.getElementById('cmpExport');
            if (!btn || btn.disabled) { return { ok: false, msg: '还没有可导出的对比结论' }; }
            var orig = URL.createObjectURL;
            var cap = null;
            URL.createObjectURL = function (b) { cap = b; return orig.call(URL, b); };
            try { btn.click(); } catch (e) { URL.createObjectURL = orig; return { ok: false, msg: String(e) }; }
            await sleep(300);
            URL.createObjectURL = orig;
            if (!cap) { return { ok: false, msg: '没有生成文件（可点「网页版」用原页面导出）' }; }
            var buf = await cap.arrayBuffer();
            var bytes = new Uint8Array(buf);
            var s = '';
            var CH = 0x8000;
            for (var i = 0; i < bytes.length; i += CH) {
              s += String.fromCharCode.apply(null, bytes.subarray(i, i + CH));
            }
            var dn = ((document.getElementById('cmpDocName') || {}).textContent || '').split('（')[0];
            var base = String(dn || '报告核对').replace(/\.[^.]+$/, '').replace(/[\\/:*?"<>|]/g, '_');
            return { ok: true, b64: btoa(s), base: base };
        """.trimIndent()
        session.eval(code) { raw ->
            busy = 0
            status = ""
            val o = runCatching { JSONObject(raw ?: "{}") }.getOrNull()
            if (o == null || !o.optBoolean("ok")) {
                err = o?.optString("msg").orEmpty().ifEmpty { "导出失败，请重试" }
                return@eval
            }
            val data = runCatching { Base64.decode(o.optString("b64"), Base64.DEFAULT) }.getOrNull()
            if (data == null) {
                err = "导出失败，请重试"
                return@eval
            }
            val base = o.optString("base").ifEmpty { "报告核对" }
            val name = base + "-核对结论.docx"
            val f = FileStore.save(ctx, data, name, AccCat.Checks)
            if (f != null) tip("已导出：" + f.name + "（文件管理 · 核查结果）") else err = "保存失败，请检查可用存储空间"
        }
    }

    fun clearAll() {
        if (busy != 0) return
        docName = ""
        xlsName = ""
        bothReady = false
        summary = ""
        issues = emptyList()
        codes = 0
        compared = 0
        err = ""
        toast = ""
        session.eval(
            """
            var d = document.getElementById('cmpDocInput'); if (d) { d.value = ''; }
            var x = document.getElementById('cmpXlsInput'); if (x) { x.value = ''; }
            var dn = document.getElementById('cmpDocName'); if (dn) { dn.textContent = ''; }
            var xn = document.getElementById('cmpXlsName'); if (xn) { xn.textContent = ''; }
            var t = document.querySelector('#cmpTable tbody'); if (t) { t.innerHTML = ''; }
            var s = document.getElementById('cmpSummary'); if (s) { s.textContent = ''; }
            return { ok: true };
            """.trimIndent()
        ) { }
    }

    val docPicker = rememberLauncherForActivityResult(ActivityResultContracts.OpenDocument()) { uri ->
        if (uri == null) return@rememberLauncherForActivityResult
        val name = queryName(ctx, uri)
        val bytes = runCatching { ctx.contentResolver.openInputStream(uri)?.use { it.readBytes() } }.getOrNull()
        if (bytes == null) { err = "读取文件失败，请重试"; return@rememberLauncherForActivityResult }
        pick("doc", name, bytes)
    }
    val xlsPicker = rememberLauncherForActivityResult(ActivityResultContracts.OpenDocument()) { uri ->
        if (uri == null) return@rememberLauncherForActivityResult
        val name = queryName(ctx, uri)
        val bytes = runCatching { ctx.contentResolver.openInputStream(uri)?.use { it.readBytes() } }.getOrNull()
        if (bytes == null) { err = "读取文件失败，请重试"; return@rememberLauncherForActivityResult }
        pick("xls", name, bytes)
    }

    fun launchSys(kind: String) {
        if (kind == "doc") docPicker.launch(
            arrayOf(
                "application/vnd.openxmlformats-officedocument.wordprocessingml.document",
                "application/msword",
                "*/*",
            )
        ) else xlsPicker.launch(
            arrayOf(
                "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet",
                "application/vnd.ms-excel",
                "*/*",
            )
        )
    }


    LazyColumn(
        Modifier.fillMaxSize(),
        verticalArrangement = Arrangement.spacedBy(12.dp),
        contentPadding = PaddingValues(start = 16.dp, end = 16.dp, top = 6.dp, bottom = 96.dp),
    ) {
        // 大标题当列表首项，随页面上滑（对齐 iOS）
        item { top() }
        // 1. 头部卡：说明 + 两个选择行 + 操作按钮
        item {
            GlassCard(Modifier.fillMaxWidth()) {
                Column(Modifier.padding(16.dp), verticalArrangement = Arrangement.spacedBy(12.dp)) {
                    Text(
                        "按附表合计口径核对正文：审计费计算表各合计列、三张汇总对比表、规模表、审减原因分类汇总，逐项与正文金额比对。",
                        fontSize = 12.sp, color = Acc.Muted, lineHeight = 19.sp,
                    )
                    CmpDropRow("报告正文", docName, false) { sheetKind = "doc" }
                    CmpDropRow("报告附表", xlsName, true) { sheetKind = "xls" }

                    Row(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                        Box(
                            Modifier
                                .weight(1f)
                                .height(44.dp)
                                .clip(RoundedCornerShape(15.dp))
                                .then(
                                    if (bothReady && busy == 0) Modifier.background(Acc.brandGradient)
                                    else Modifier.background(Acc.Muted2.copy(alpha = 0.35f))
                                )
                                .clickable(enabled = bothReady && busy == 0) { runCompare() },
                            contentAlignment = Alignment.Center,
                        ) {
                            Text(
                                if (summary.isNotEmpty()) "重新对比" else "开始对比",
                                color = Color.White, fontSize = 15.sp, fontWeight = FontWeight.SemiBold,
                            )
                        }
                        Box(
                            Modifier
                                .height(44.dp)
                                .clip(RoundedCornerShape(14.dp))
                                .background(Acc.Muted2.copy(alpha = 0.14f))
                                .clickable { clearAll() }
                                .padding(horizontal = 20.dp),
                            contentAlignment = Alignment.Center,
                        ) {
                            Text("清空", color = Acc.Muted, fontSize = 14.sp, fontWeight = FontWeight.Medium)
                        }
                    }
                }
            }
        }

        // 2. 提示条（错误红 / 成功绿）
        if (err.isNotEmpty()) item { CmpTip(err, true) }
        if (toast.isNotEmpty()) item { CmpTip(toast, false) }

        // 3. 忙卡
        if (busy != 0) {
            item {
                GlassCard(Modifier.fillMaxWidth()) {
                    Row(
                        Modifier.padding(16.dp),
                        verticalAlignment = Alignment.CenterVertically,
                    ) {
                        CircularProgressIndicator(Modifier.size(18.dp), strokeWidth = 2.dp, color = Acc.Brand)
                        Spacer(Modifier.width(12.dp))
                        Text(status.ifEmpty { "处理中…" }, fontSize = 14.sp, fontWeight = FontWeight.Medium, color = Acc.Ink)
                    }
                }
            }
        }

        // 4. 结果卡
        if (summary.isNotEmpty() && busy == 0) {
            item {
                val badCount = issues.count { it.bad }
                val warnCount = issues.count { !it.bad }
                val tone = if (badCount > 0) Acc.Danger else if (warnCount > 0) Acc.Warn else Acc.Ok
                GlassCard(Modifier.fillMaxWidth()) {
                    Column(Modifier.padding(16.dp), verticalArrangement = Arrangement.spacedBy(14.dp)) {
                        Row(verticalAlignment = Alignment.CenterVertically) {
                            Text(
                                if (badCount > 0) "发现问题" else if (warnCount > 0) "有提示" else "通过",
                                fontSize = 16.sp, fontWeight = FontWeight.Bold, color = tone,
                                modifier = Modifier
                                    .clip(CircleShape)
                                    .background(tone.copy(alpha = 0.12f))
                                    .padding(horizontal = 12.dp, vertical = 5.dp),
                            )
                            Spacer(Modifier.weight(1f))
                            Text("问题 ${issues.size} 条", fontSize = 13.sp, color = Acc.Muted, fontWeight = FontWeight.Medium)
                        }
                        Row(horizontalArrangement = Arrangement.spacedBy(22.dp)) {
                            CmpStat("附表项目", if (codes > 0) codes.toString() else "—")
                            CmpStat("比对项", if (compared > 0) compared.toString() else "—")
                            CmpStat("金额不一致", badCount.toString())
                            CmpStat("提示", warnCount.toString())
                        }
                        if (summary.isNotEmpty()) {
                            Text(summary, fontSize = 11.sp, color = Acc.Muted, lineHeight = 17.sp)
                        }
                        if (issues.isNotEmpty()) {
                            Box(Modifier.fillMaxWidth().height(0.7.dp).background(Acc.Border.copy(alpha = 0.5f)))
                            issues.take(60).forEach { x ->
                                val c = if (x.bad) Acc.Danger else Acc.Warn
                                Column(Modifier.fillMaxWidth()) {
                                    Row(verticalAlignment = Alignment.CenterVertically) {
                                        Text(
                                            x.cat,
                                            fontSize = 10.sp, color = c,
                                            modifier = Modifier
                                                .clip(CircleShape)
                                                .background(c.copy(alpha = 0.12f))
                                                .padding(horizontal = 7.dp, vertical = 2.dp),
                                        )
                                        if (x.place.isNotEmpty()) {
                                            Spacer(Modifier.width(6.dp))
                                            Text(x.place, fontSize = 10.sp, color = Acc.Muted2, maxLines = 1, overflow = TextOverflow.Ellipsis)
                                        }
                                    }
                                    Spacer(Modifier.height(3.dp))
                                    Text(x.text, fontSize = 12.sp, color = Acc.Ink, lineHeight = 18.sp)
                                    Spacer(Modifier.height(9.dp))
                                }
                            }
                            if (issues.size > 60) {
                                Text("仅显示前 60 条，完整清单请导出 Word", fontSize = 11.sp, color = Acc.Muted2)
                            }
                        }
                        Box(
                            Modifier
                                .fillMaxWidth()
                                .height(42.dp)
                                .clip(RoundedCornerShape(13.dp))
                                .background(if (busy != 0) Acc.Brand.copy(alpha = 0.5f) else Acc.Brand)
                                .clickable(enabled = busy == 0) { exportWord() },
                            contentAlignment = Alignment.Center,
                        ) {
                            Text(
                                "导出结果（存到文件管理）",
                                color = Color.White, fontSize = 13.sp, fontWeight = FontWeight.Medium,
                            )
                        }
                    }
                }
            }
        }

        // 5. 未出结果时的引导卡
        if (summary.isEmpty() && busy == 0) {
            item {
                GlassCard(Modifier.fillMaxWidth()) {
                    Column(Modifier.padding(16.dp), verticalArrangement = Arrangement.spacedBy(14.dp)) {
                        Text("核对流程", fontSize = 15.sp, fontWeight = FontWeight.SemiBold, color = Acc.Ink)
                        CmpGuideRow("1", "选报告正文", "支持 .doc / .docx，本机解析，不上传服务器")
                        CmpGuideRow("2", "选报告附表", "支持 .xlsx / .xlsm / .xls，读取审计费与汇总表")
                        CmpGuideRow("3", "开始对比", "逐项核对金额，结果自动存进「文件管理 · 核查结果」")
                    }
                }
            }
        }
    }

    if (sheetKind.isNotEmpty()) {
        CmpPickSheet(
            kind = sheetKind,
            onDismiss = { sheetKind = "" },
            onPickLocal = { f ->
                val data = FileStore.read(ctx, f)
                val k = sheetKind
                sheetKind = ""
                if (data == null) err = "读取失败，可能不是本账号保存的文件"
                else pick(k, f.name, data)
            },
            onPickHistory = { row ->
                val k = sheetKind
                sheetKind = ""
                busy = 1
                status = "正在取这条记录的附表原件…"
                ChkCenter.fetchSrcData(row) { data ->
                    if (data == null || data.isEmpty()) {
                        busy = 0
                        status = ""
                        err = "附表原件下载失败，请重试"
                    } else {
                        busy = 0
                        status = ""
                        var nm = row.file.ifEmpty { row.displayName + ".xlsx" }
                        if (!nm.contains(".")) nm = row.displayName + ".xlsx"
                        // 原件同时留一份到「文件管理 · 附表」，再用它去核对
                        FileStore.saveReplace(ctx, data, nm, AccCat.Annex)
                        pick(if (k.isEmpty()) "xls" else k, nm, data)
                    }
                }
            },
            onBrowse = { kind -> sheetKind = ""; launchSys(if (kind.isEmpty()) "doc" else kind) },
        )
    }
}

@Composable
private fun CmpTip(text: String, bad: Boolean) {
    val c = if (bad) Acc.Danger else Acc.Ok
    Row(
        Modifier
            .fillMaxWidth()
            .clip(RoundedCornerShape(16.dp))
            .background(c.copy(alpha = 0.10f))
            .border(0.8.dp, c.copy(alpha = 0.16f), RoundedCornerShape(16.dp))
            .padding(14.dp),
        verticalAlignment = Alignment.Top,
    ) {
        Text(if (bad) "!" else "✓", fontSize = 15.sp, fontWeight = FontWeight.Bold, color = c)
        Spacer(Modifier.width(10.dp))
        Text(text, fontSize = 13.sp, color = Acc.Ink, lineHeight = 19.sp)
    }
}

@Composable
private fun CmpDropRow(title: String, name: String, isSheet: Boolean, onPick: () -> Unit) {
    val filled = name.isNotEmpty()
    val tint = if (filled) Acc.Ok else Acc.Brand
    Row(
        Modifier
            .fillMaxWidth()
            .clip(RoundedCornerShape(14.dp))
            .background(Color.White.copy(alpha = 0.66f))
            .border(0.8.dp, Acc.Border.copy(alpha = 0.55f), RoundedCornerShape(14.dp))
            .clickable { onPick() }
            .padding(12.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Box(
            Modifier
                .size(38.dp)
                .clip(RoundedCornerShape(10.dp))
                .background(tint.copy(alpha = 0.12f)),
            contentAlignment = Alignment.Center,
        ) {
            if (filled) {
                Text("✓", fontSize = 15.sp, fontWeight = FontWeight.Bold, color = tint)
            } else {
                TabGlyph(if (isSheet) TabIcon.Stack else TabIcon.DocSearch, tint = tint, size = 19.dp)
            }
        }
        Spacer(Modifier.width(12.dp))
        Column(Modifier.weight(1f)) {
            Text(title, fontSize = 14.sp, fontWeight = FontWeight.Medium, color = Acc.Ink)
            Text(
                name.ifEmpty { "点击选择文件" },
                fontSize = 11.sp,
                color = if (filled) Acc.Muted else Acc.Muted2,
                maxLines = 2,
                overflow = TextOverflow.Ellipsis,
            )
        }
        Text("›", fontSize = 16.sp, color = Acc.Muted2)
    }
}

@Composable
private fun CmpGuideRow(no: String, title: String, detail: String) {
    Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.Top) {
        Box(
            Modifier.size(22.dp).clip(CircleShape).background(Acc.brandGradient),
            contentAlignment = Alignment.Center,
        ) {
            Text(no, fontSize = 11.sp, fontWeight = FontWeight.Bold, color = Color.White)
        }
        Spacer(Modifier.width(10.dp))
        Column(Modifier.weight(1f)) {
            Text(title, fontSize = 13.sp, fontWeight = FontWeight.Medium, color = Acc.Ink)
            Text(detail, fontSize = 11.sp, color = Acc.Muted, lineHeight = 16.sp)
        }
    }
}

@Composable
private fun CmpStat(label: String, value: String) {
    Column {
        Text(label, fontSize = 10.sp, color = Acc.Muted2)
        Text(value, fontSize = 15.sp, fontWeight = FontWeight.SemiBold, color = Acc.Ink)
    }
}

/**
 * 选文件弹层：对齐 iOS CmpFileSheet —— App 内文件（可点）→ 附表核查历史（仅通过）→ 从「文件」App 选择
 */
@Composable
private fun CmpPickSheet(
    kind: String,
    onDismiss: () -> Unit,
    onPickLocal: (com.acc.tb.data.AccFile) -> Unit,
    onPickHistory: (ChkStore.HistRow) -> Unit,
    onBrowse: (String) -> Unit,
) {
    val ctx = LocalContext.current
    val exts = if (kind == "doc") listOf("docx", "doc") else listOf("xlsx", "xlsm", "xls")
    val files = remember(kind) {
        val seen = HashSet<String>()
        val out = ArrayList<com.acc.tb.data.AccFile>()
        for (c in listOf(AccCat.Reports, AccCat.Annex, AccCat.Checks)) {
            for (f in FileStore.list(ctx, c)) {
                if (!exts.contains(f.ext.lowercase())) continue
                if (!seen.add(f.name.lowercase())) continue
                out.add(f)
            }
        }
        out.sortedByDescending { it.date }
    }
    androidx.compose.runtime.LaunchedEffect(Unit) { if (ChkCenter.history.isEmpty()) ChkCenter.loadHistory() }
    val passed = ChkCenter.history.filter { it.pass }.sortedByDescending { it.ts }

    AccSheetHost(onDismiss = onDismiss, grabber = true, cardColor = Color(0xFFF7F9FD)) {
        val close = sheetClose()
        Column(
            Modifier
                .widthIn(max = 560.dp)
                .fillMaxWidth()
                .padding(start = 16.dp, end = 16.dp, top = 14.dp, bottom = 16.dp),
        ) {
            Text(
                if (kind == "doc") "选择报告正文" else "选择报告附表",
                fontSize = 16.sp, fontWeight = FontWeight.Bold, color = Acc.Ink,
            )
            Spacer(Modifier.height(10.dp))
            Column(
                Modifier
                    .heightIn(max = 460.dp)
                    .fillMaxWidth()
                    .clip(RoundedCornerShape(16.dp))
                    .background(Color.White),
            ) {
                LazyColumn(Modifier.fillMaxWidth()) {
                    if (kind == "xls" && passed.isNotEmpty()) {
                        item { CmpSheetHeader("附表核查历史 · 仅通过") }
                        items(passed.size) { i ->
                            val r = passed[i]
                            CmpSheetRow(
                                title = r.displayName,
                                sub = "${r.timeText} · ${r.projTotal} 个项目 · ${r.codeCount} 个编码",
                            ) { onPickHistory(r) }
                        }
                    }
                    item { CmpSheetHeader("App 内文件") }
                    if (files.isEmpty()) {
                        item {
                            Text(
                                "这一栏还没有可用的 ${if (kind == "doc") ".docx" else ".xlsx"} 文件",
                                fontSize = 12.sp, color = Acc.Muted2,
                                modifier = Modifier.padding(horizontal = 14.dp, vertical = 10.dp),
                            )
                        }
                    } else {
                        items(files.size) { i ->
                            val f = files[i]
                            CmpSheetRow(
                                title = f.name,
                                sub = "${f.sizeText} · ${f.dateText}",
                            ) { onPickLocal(f) }
                        }
                    }
                    item { CmpSheetHeader("其它") }
                    item {
                        CmpSheetRow("从「文件」App 选择", "打开系统文件选择器，选手机里的文件", accent = true) {
                            onBrowse(kind)
                        }
                    }
                }
            }
            Spacer(Modifier.height(12.dp))
            Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.End) {
                Box(
                    Modifier
                        .height(40.dp)
                        .clip(RoundedCornerShape(13.dp))
                        .background(Acc.Muted2.copy(alpha = 0.14f))
                        .clickable { close() }
                        .padding(horizontal = 20.dp),
                    contentAlignment = Alignment.Center,
                ) { Text("取消", fontSize = 14.sp, color = Acc.Muted) }
            }
        }
    }
}

@Composable
private fun CmpSheetHeader(t: String) {
    Text(
        t,
        fontSize = 11.sp,
        fontWeight = FontWeight.SemiBold,
        color = Acc.Muted2,
        modifier = Modifier
            .fillMaxWidth()
            .background(Color(0xFFF4F7FC))
            .padding(horizontal = 14.dp, vertical = 7.dp),
    )
}

@Composable
private fun CmpSheetRow(title: String, sub: String, accent: Boolean = false, onClick: () -> Unit) {
    Column(
        Modifier
            .fillMaxWidth()
            .clickable { onClick() }
            .padding(horizontal = 14.dp, vertical = 11.dp),
    ) {
        Text(
            title,
            fontSize = 13.sp,
            color = if (accent) Acc.Brand else Acc.Ink,
            maxLines = 1,
            overflow = TextOverflow.Ellipsis,
        )
        if (sub.isNotEmpty()) {
            Text(sub, fontSize = 10.5.sp, color = Acc.Muted2, maxLines = 1, overflow = TextOverflow.Ellipsis)
        }
    }
    Box(Modifier.fillMaxWidth().padding(start = 14.dp).height(0.6.dp).background(Acc.Border.copy(alpha = 0.35f)))
}

package com.acc.tb.ui

import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.background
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
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.Divider
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.acc.tb.chk.ChkCenter
import com.acc.tb.chk.SendAmount
import com.acc.tb.data.AccCat
import com.acc.tb.data.FileStore
import com.acc.tb.data.Prefs
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext

/**
 * 送审金额一致性（对齐 iOS SendAmountView）：
 * 选附表 → 粘贴「编码 金额」→ 开始比对 → 统计 / 明细 / 导出 CSV。
 */
@Composable
fun SendAmountScreen(onClose: () -> Unit) {
    val ctx = LocalContext.current
    val scope = rememberCoroutineScope()
    val prefs = remember { Prefs(ctx) }

    var text by remember { mutableStateOf(prefs.sendText) }
    var fileNames by remember { mutableStateOf<List<String>>(emptyList()) }
    var files by remember { mutableStateOf<List<Pair<String, ByteArray>>>(emptyList()) }
    var results by remember { mutableStateOf<List<SendAmount.Result>>(emptyList()) }
    var bad by remember { mutableStateOf<List<SendAmount.BadLine>>(emptyList()) }
    var error by remember { mutableStateOf("") }
    var busy by remember { mutableStateOf(false) }
    var ran by remember { mutableStateOf(false) }

    val picker = rememberLauncherForActivityResult(ActivityResultContracts.OpenMultipleDocuments()) { uris ->
        if (uris.isEmpty()) return@rememberLauncherForActivityResult
        scope.launch {
            val loaded = withContext(Dispatchers.IO) {
                uris.mapNotNull { u ->
                    val bytes = runCatching { ctx.contentResolver.openInputStream(u)?.use { it.readBytes() } }.getOrNull()
                    if (bytes == null) null else queryName(ctx, u) to bytes
                }
            }
            if (loaded.isNotEmpty()) {
                files = loaded
                fileNames = loaded.map { it.first }
                results = emptyList()
                ran = false
                error = ""
            } else {
                error = "读取失败，请重试或换个位置的文件"
            }
        }
    }

    val pass = results.isEmpty() || (results.none { it.verdict == "不一致" || it.verdict == "附表不一致" || it.verdict == "表中无此编码" })

    // 草稿在退出时一并落盘：卡片改成下滑/点遮罩关闭后，没有「返回」按钮来存这份粘贴内容
    DisposableEffect(Unit) { onDispose { prefs.sendText = text } }

    Column(Modifier.fillMaxSize().background(Acc.pageStops[0])) {
        Box(
            Modifier
                .fillMaxWidth()
                .statusBarsPadding()
                .padding(horizontal = 12.dp, vertical = 10.dp),
            contentAlignment = Alignment.Center,
        ) {
            Text("送审金额一致性", fontSize = 16.sp, fontWeight = FontWeight.SemiBold, color = Acc.Ink)
        }

        LazyColumn(
            Modifier.fillMaxSize(),
            contentPadding = PaddingValues(start = 16.dp, end = 16.dp, bottom = 28.dp),
            verticalArrangement = Arrangement.spacedBy(12.dp),
        ) {
            // 1. 选附表
            item {
                GlassCard(Modifier.fillMaxWidth(), corner = 18.dp) {
                    Column(Modifier.padding(16.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
                        Row(
                            Modifier.fillMaxWidth().clickable { picker.launch(arrayOf("application/vnd.openxmlformats-officedocument.spreadsheetml.sheet", "application/vnd.ms-excel", "*/*")) },
                            verticalAlignment = Alignment.CenterVertically,
                        ) {
                            Text("＋", fontSize = 15.sp, color = Acc.Brand)
                            Spacer(Modifier.width(10.dp))
                            Text(
                                if (fileNames.isEmpty()) "选择附表（可多选）" else "已选 ${fileNames.size} 份，重新选择",
                                fontSize = 14.sp,
                                color = Acc.Ink,
                            )
                            Spacer(Modifier.weight(1f))
                            Text("›", fontSize = 16.sp, color = Acc.Muted2)
                        }
                        fileNames.forEach { n ->
                            Text(n, fontSize = 11.sp, color = Acc.Muted, maxLines = 1, overflow = TextOverflow.Ellipsis)
                        }
                        Text(
                            "金额取「审计费计算表」该编码合计行的送审金额，没有才用汇总表送审合计。解析在本机完成。",
                            fontSize = 11.sp,
                            color = Acc.Muted2,
                            lineHeight = 16.sp,
                        )
                    }
                }
            }

            // 2. 线上送审金额
            item {
                GlassCard(Modifier.fillMaxWidth(), corner = 18.dp) {
                    Column(Modifier.padding(16.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
                        Text("线上送审金额", fontSize = 13.sp, fontWeight = FontWeight.SemiBold, color = Acc.Ink)
                        Box(
                            Modifier
                                .fillMaxWidth()
                                .height(150.dp)
                                .clip(RoundedCornerShape(12.dp))
                                .background(Color(0xFFF4F7FC))
                                .padding(12.dp),
                        ) {
                            if (text.isEmpty()) {
                                Text(
                                    "项目编码 送审金额\n例：\nSGTB202401001 1250000.00\nSGTB202401002 836500.5",
                                    fontSize = 12.sp,
                                    fontFamily = FontFamily.Monospace,
                                    color = Acc.Muted2,
                                    lineHeight = 18.sp,
                                )
                            }
                            BasicTextField(
                                value = text,
                                onValueChange = { text = it },
                                modifier = Modifier.fillMaxSize(),
                                textStyle = TextStyle(fontSize = 13.sp, color = Acc.Ink, fontFamily = FontFamily.Monospace),
                                cursorBrush = SolidColor(Acc.Brand),
                            )
                        }
                        Text(
                            "一行一条，编码在前、金额在后，空格或逗号分隔；以 # 开头的行忽略。",
                            fontSize = 11.sp,
                            color = Acc.Muted2,
                            lineHeight = 16.sp,
                        )
                    }
                }
            }

            // 3. 未识别的行
            if (bad.isNotEmpty()) {
                item {
                    GlassCard(Modifier.fillMaxWidth(), corner = 18.dp) {
                        Column(Modifier.padding(16.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) {
                            Text("未识别的行（${bad.size}）", fontSize = 13.sp, fontWeight = FontWeight.SemiBold, color = Acc.Ink)
                            bad.forEach { b ->
                                Text(
                                    "第 ${b.line} 行未识别：${b.raw}",
                                    fontSize = 11.sp,
                                    fontFamily = FontFamily.Monospace,
                                    color = Color(0xFFE08A1E),
                                )
                            }
                        }
                    }
                }
            }

            // 4. 开始比对
            item {
                Box(
                    Modifier
                        .fillMaxWidth()
                        .height(46.dp)
                        .clip(RoundedCornerShape(14.dp))
                        .background(if (busy) androidx.compose.ui.graphics.Brush.linearGradient(listOf(Acc.Brand.copy(alpha = 0.5f), Acc.Brand.copy(alpha = 0.5f))) else Acc.brandGradient)
                        .clickable(enabled = !busy) {
                            prefs.sendText = text
                            val (rows, bads) = SendAmount.parse(text)
                            bad = bads
                            if (rows.isEmpty()) {
                                results = emptyList()
                                ran = false
                                error = if (bads.isEmpty()) {
                                    "请粘贴至少一条「项目编码 + 送审金额」，一行一条"
                                } else {
                                    "没识别到数据行：编码在前、金额在后，用空格或逗号分隔"
                                }
                                return@clickable
                            }
                            if (files.isEmpty()) {
                                results = emptyList()
                                ran = false
                                error = "先选附表，再比对"
                                return@clickable
                            }
                            error = ""
                            busy = true
                            scope.launch {
                                val out = withContext(Dispatchers.Default) {
                                    SendAmount.run(files, rows, ChkCenter.config())
                                }
                                results = out.first
                                error = out.second
                                busy = false
                                ran = true
                            }
                        },
                    contentAlignment = Alignment.Center,
                ) {
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        if (busy) {
                            CircularProgressIndicator(Modifier.size(16.dp), strokeWidth = 2.dp, color = Color.White)
                            Spacer(Modifier.width(8.dp))
                        }
                        Text(if (busy) "比对中…" else "开始比对", fontSize = 15.sp, fontWeight = FontWeight.SemiBold, color = Color.White)
                    }
                }
            }

            if (error.isNotEmpty()) {
                item {
                    Text(error, fontSize = 12.sp, color = Color(0xFFD33A3A), modifier = Modifier.padding(horizontal = 4.dp))
                }
            }

            if (ran && results.isNotEmpty()) {
                item {
                    GlassCard(Modifier.fillMaxWidth(), corner = 18.dp) {
                        Column(Modifier.padding(16.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
                            Row(verticalAlignment = Alignment.CenterVertically) {
                                Text(
                                    if (pass) "通过" else "不通过",
                                    fontSize = 15.sp,
                                    fontWeight = FontWeight.Bold,
                                    color = if (pass) Color(0xFF1F9D55) else Color(0xFFD33A3A),
                                )
                                Spacer(Modifier.weight(1f))
                                Text("共 ${results.size} 条", fontSize = 11.sp, color = Acc.Muted)
                            }
                            Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                                SStat("一致", results.count { it.verdict == "一致" }, Color(0xFF1F9D55), Modifier.weight(1f))
                                SStat("不一致", results.count { it.verdict == "不一致" }, Color(0xFFD33A3A), Modifier.weight(1f))
                                SStat("无此编码", results.count { it.verdict == "表中无此编码" }, Color(0xFFE08A1E), Modifier.weight(1f))
                                SStat("金额缺失", results.count { it.verdict == "金额缺失" }, Acc.Muted, Modifier.weight(1f))
                                val conflict = results.count { it.verdict == "附表不一致" }
                                if (conflict > 0) SStat("附表冲突", conflict, Color(0xFF8B5CF6), Modifier.weight(1f))
                            }
                        }
                    }
                }

                items(results.size) { i ->
                    val r = results[i]
                    GlassCard(Modifier.fillMaxWidth(), corner = 14.dp) {
                        Column(Modifier.padding(14.dp), verticalArrangement = Arrangement.spacedBy(3.dp)) {
                            Row(verticalAlignment = Alignment.CenterVertically) {
                                Text(r.code, fontSize = 12.sp, fontFamily = FontFamily.Monospace, color = Acc.Ink)
                                Spacer(Modifier.weight(1f))
                                Text(
                                    r.verdict,
                                    fontSize = 11.sp,
                                    fontWeight = FontWeight.Medium,
                                    color = when (r.verdict) {
                                        "一致" -> Color(0xFF1F9D55)
                                        "不一致" -> Color(0xFFD33A3A)
                                        "表中无此编码" -> Color(0xFFE08A1E)
                                        "附表不一致" -> Color(0xFF8B5CF6)
                                        else -> Acc.Muted
                                    },
                                )
                            }
                            Text(line(r), fontSize = 11.sp, fontFamily = FontFamily.Monospace, color = Acc.Muted)
                            if (r.note.isNotEmpty()) {
                                Text(r.note, fontSize = 10.sp, color = Acc.Muted2, lineHeight = 15.sp)
                            }
                        }
                    }
                }

                item {
                    Box(
                        Modifier
                            .fillMaxWidth()
                            .height(44.dp)
                            .clip(RoundedCornerShape(14.dp))
                            .background(Color.White.copy(alpha = 0.7f))
                            .clickable {
                                val name = "送审金额一致性.csv"
                                val ok = FileStore.save(ctx, SendAmount.csv(results).toByteArray(Charsets.UTF_8), name, AccCat.Checks) != null
                                ChkCenter.toast = if (ok) "已导出：$name" else "导出失败，请重试"
                            },
                        contentAlignment = Alignment.Center,
                    ) {
                        Text("导出比对结果（CSV）", fontSize = 13.sp, fontWeight = FontWeight.Medium, color = Acc.Brand)
                    }
                }
            }
        }
    }
}

@Composable
private fun SStat(label: String, value: Int, color: Color, modifier: Modifier = Modifier) {
    Column(modifier, horizontalAlignment = Alignment.CenterHorizontally) {
        Text("$value", fontSize = 14.sp, fontWeight = FontWeight.SemiBold, color = color)
        Text(label, fontSize = 9.sp, color = Acc.Muted, textAlign = TextAlign.Center)
    }
}

private fun line(r: SendAmount.Result): String {
    val parts = ArrayList<String>()
    r.input?.let { parts.add("线上 " + SendAmount.money(it)) }
    r.table?.let { parts.add("附表 " + SendAmount.money(it)) }
    r.diff?.takeIf { it != 0.0 }?.let { parts.add("差 " + SendAmount.money(it)) }
    return if (parts.isEmpty()) "—" else parts.joinToString("   ")
}

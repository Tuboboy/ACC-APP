package com.acc.tb.ui

import android.content.Context
import android.net.Uri
import android.provider.OpenableColumns
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.aspectRatio
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Divider
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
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
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.PathEffect
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.acc.tb.chk.ChkCenter
import com.acc.tb.chk.ChkNum
import com.acc.tb.web.WebSession
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext

/**
 * 附表核查首页，逐块对齐 iOS ChkView：
 * 项目层级卡 → 提示行 → 选表卡 → 从文件管理选表 → 核查工具 → 结果卡 → 核查记录。
 */
@Composable
fun ChkScreen(
    session: WebSession?,
    user: String = "",
    onOpenRep: () -> Unit = {},
    onSubPage: (Boolean) -> Unit = {},
    top: @Composable () -> Unit = {},
    onImmersive: (Boolean) -> Unit = {},
) {
    val ctx = LocalContext.current
    val scope = rememberCoroutineScope()

    var showParams by remember { mutableStateOf(false) }
    var showAnnexPick by remember { mutableStateOf(false) }
    var tool by remember { mutableStateOf("") }       // "" / send / report
    var historyOpen by remember { mutableStateOf(false) }
    // 二级卡片的开关和"里面显示哪一页"分开记：关闭时只关开关，内容留到退场动画结束再复位，
    // 否则退场那 200ms 卡片里会先被换成另一页（亮白），看起来就是关的时候闪一下
    var subOpen by remember { mutableStateOf(false) }
    var subKind by remember { mutableStateOf("send") }   // send / history
    // 送审金额一致性 / 全部记录 / 一键生成报告都是盖在上面的卡片，根页（含大标题和底栏）保持不动，
    // 不能再让外层隐藏标题，否则卡片弹出来时背景会整体往上一跳
    var pendingDelete by remember { mutableStateOf<com.acc.tb.web.ChkStore.HistRow?>(null) }

    // 系统返回：先关二级页（全部记录 / 送审金额一致性），别直接退出 App
    androidx.activity.compose.BackHandler(enabled = subOpen) { subOpen = false }

    // 二级页打开时通知外层藏底栏（底栏是浮层，不藏的话会压在卡片的底部按钮上）
    androidx.compose.runtime.LaunchedEffect(subOpen) { onImmersive(subOpen) }

    // 进页先拉历史：WebView 首屏 about:blank 阶段 localStorage 还取不到，等 ready 后重试两次
    androidx.compose.runtime.LaunchedEffect(Unit) {
        repeat(3) { i ->
            kotlinx.coroutines.delay(if (i == 0) 700L else 2500L)
            if (ChkCenter.history.isNotEmpty()) return@LaunchedEffect
            ChkCenter.loadHistory()
        }
    }

    // 多选附表：一次可挑多份 .xlsx/.xlsm/.xls
    val picker = rememberLauncherForActivityResult(ActivityResultContracts.OpenMultipleDocuments()) { uris ->
        if (uris.isEmpty()) {
            ChkCenter.noteCancel()
            return@rememberLauncherForActivityResult
        }
        val names = uris.map { queryName(ctx, it) }
        ChkCenter.notePick(names)
        scope.launch {
            val files = withContext(Dispatchers.IO) {
                uris.mapIndexedNotNull { i, u ->
                    val bytes = runCatching { ctx.contentResolver.openInputStream(u)?.use { it.readBytes() } }.getOrNull()
                    if (bytes == null) null else names[i] to bytes
                }
            }
            if (files.isEmpty()) {
                ChkCenter.error = "没有拿到文件内容，请重试（或换个位置的文件）"
                return@launch
            }
            ChkCenter.run(files)
        }
    }

    // 送审金额一致性 / 全部记录：全 App 统一的二级页推入动效，核查首页留在下面不重建
    SheetSlide(
        open = subOpen,
        modifier = Modifier.fillMaxSize(),
        onDismiss = { subOpen = false },
        onClosed = {},   // 同上：关到底不再动状态，避免卸载那一帧连带重组根页
        root = {
    LazyColumn(
        Modifier.fillMaxSize(),
        // 底栏是浮层：滚动内容自己留出让位，最后一排才能滚到浮岛上方（对齐 iOS 的 104）
        contentPadding = PaddingValues(start = 16.dp, end = 16.dp, top = 6.dp, bottom = 96.dp),
        verticalArrangement = Arrangement.spacedBy(12.dp),
    ) {
        // 大标题当列表首项：跟着页面一起上滑（对齐 iOS 把 ACCHeader 放进 ScrollView 的做法）
        item { top() }
        item { RegionCard(onParams = { showParams = true }) }

        ChkCenter.error?.takeIf { it.isNotEmpty() }?.let { e ->
            item { NoticeRow(e, Color(0xFFC7403C), "!") }
        }
        if (ChkCenter.pickNote.isNotEmpty()) {
            item {
                Row(Modifier.fillMaxWidth().padding(horizontal = 4.dp), verticalAlignment = Alignment.CenterVertically) {
                    Text("○", fontSize = 11.sp, color = Acc.Muted2)
                    Spacer(Modifier.width(6.dp))
                    Text(ChkCenter.pickNote, fontSize = 12.sp, color = Acc.Muted2, maxLines = 1, overflow = TextOverflow.Ellipsis)
                }
            }
        }
        if (ChkCenter.status.isNotEmpty() && !ChkCenter.busy) {
            item {
                Row(
                    Modifier
                        .fillMaxWidth()
                        .clip(RoundedCornerShape(16.dp))
                        .background(Acc.Brand.copy(alpha = 0.08f))
                        .padding(14.dp),
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    Text("◐", fontSize = 13.sp, color = Acc.Brand)
                    Spacer(Modifier.width(9.dp))
                    Text(ChkCenter.status, fontSize = 13.sp, color = Acc.Muted2)
                }
            }
        }
        if (ChkCenter.runs.isNotEmpty() && !ChkCenter.histSaved) {
            item {
                NoticeRow(
                    "核查结果还没写进本机记录列表，导出与生成报告可能取不到这条；下拉刷新后再试",
                    Color(0xFFE08A1E),
                    "!",
                )
            }
        }

        item {
            PickCard(
                hasRuns = ChkCenter.runs.isNotEmpty(),
                onClick = {
                    if (ChkCenter.busy) {
                        ChkCenter.error = "上一份还在核查，等它跑完再选下一份"
                        return@PickCard
                    }
                    ChkCenter.error = null
                    picker.launch(
                        arrayOf(
                            "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet",
                            "application/vnd.ms-excel",
                            "*/*",
                        ),
                    )
                },
            )
        }
        item {
            Box(
                Modifier
                    .fillMaxWidth()
                    .height(44.dp)
                    .clip(RoundedCornerShape(14.dp))
                    .background(Color.White.copy(alpha = 0.55f))
                    .clickable(enabled = !ChkCenter.busy) { showAnnexPick = true },
                contentAlignment = Alignment.Center,
            ) {
                Row(verticalAlignment = Alignment.CenterVertically) {
                    Text("▣", fontSize = 13.sp, color = Acc.Brand)
                    Spacer(Modifier.width(8.dp))
                    Text("从「文件管理 · 附表」选表", fontSize = 13.sp, fontWeight = FontWeight.Medium, color = Acc.Brand)
                }
            }
        }

        item {
            ToolsCard(
                onSend = { tool = "send"; subKind = "send"; subOpen = true },
                onReport = { onOpenRep() },
            )
        }

        if (ChkCenter.busy) item { BusyCard() }

        items(ChkCenter.runs.size) { i ->
            val run = ChkCenter.runs[i]
            RunCard(
                run = run,
                onExportWord = { ChkCenter.exportRun(run) { ok -> ChkCenter.toast = if (ok) "已导出 Word 到「文件管理 · 核查结果」" else "导出失败，请重试" } },
                onExportSrc = { ChkCenter.exportRunSrc(run) { ok -> ChkCenter.toast = if (ok) "已把原件另存到「文件管理 · 附表」" else "原件下载失败" } },
            )
        }

        if (ChkCenter.runs.isNotEmpty()) {
            item {
                Box(
                    Modifier
                        .fillMaxWidth()
                        .height(42.dp)
                        .clip(RoundedCornerShape(14.dp))
                        .background(Color.White.copy(alpha = 0.55f))
                        .clickable { ChkCenter.clearRuns() },
                    contentAlignment = Alignment.Center,
                ) {
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        Text("⌃", fontSize = 13.sp, color = Acc.Brand)
                        Spacer(Modifier.width(6.dp))
                        Text("收起结果，回到核查首页", fontSize = 13.sp, fontWeight = FontWeight.Medium, color = Acc.Brand)
                    }
                }
            }
        }

        item {
            HistorySection(
                onOpenAll = { historyOpen = true; subKind = "history"; subOpen = true },
                onView = { row -> ChkCenter.loadDetail(row.idx) },
                onExportWord = { row -> ChkCenter.loadDetail(row.idx); ChkCenter.exportRecordWord(row) },
                onExportSrc = { row -> ChkCenter.exportSrc(row) },
                onDelete = { row -> pendingDelete = row },
            )
        }
    }
        },
        page = {
            if (subKind == "history") {
                ChkHistoryScreen(onClose = { subOpen = false })
            } else {
                SendAmountScreen(onClose = { subOpen = false })
            }
        },
    )

    if (showParams) {
        ParamsSheet(
            onDismiss = { showParams = false },
            onRerun = {
                showParams = false
                val last = ChkCenter.lastFiles
                if (last.isNotEmpty()) ChkCenter.run(last)
            },
        )
    }
    if (showAnnexPick) {
        AnnexPickSheet(
            onDismiss = { showAnnexPick = false },
            onPick = { files ->
                showAnnexPick = false
                ChkCenter.run(files)
            },
        )
    }
    val det = ChkCenter.detail
    if (det != null) {
        HistDetailSheet(title = ChkCenter.detailTitle, detail = det, onDismiss = { ChkCenter.detail = null })
    }
    pendingDelete?.let { row ->
        AccSheetDialog(
            onDismissRequest = { pendingDelete = null },
            title = { Text("删除核查记录") },
            text = {
                Text(
                    "确定删除「${row.displayName}」？\n${row.timeText}｜${row.verdict}\n\n" +
                        "本机会同时删除，并同步删除服务器上的这条记录；附表原件不删，仍可导出。",
                    fontSize = 13.sp,
                )
            },
            confirmButton = {
                TextButton(onClick = {
                    pendingDelete = null
                    ChkCenter.deleteRecord(row)
                    ChkCenter.toast = "已删除这条记录"
                }) { Text("删除", color = Acc.Danger) }
            },
            dismissButton = { TextButton(onClick = { pendingDelete = null }) { Text("取消") } },
        )
    }
}

// MARK: 项目层级卡

@Composable
private fun RegionCard(onParams: () -> Unit) {
    val region = ChkCenter.region
    GlassCard(Modifier.fillMaxWidth(), corner = 22.dp) {
        Column(Modifier.padding(16.dp), verticalArrangement = Arrangement.spacedBy(12.dp)) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                Text("项目层级", fontSize = 13.sp, fontWeight = FontWeight.Medium, color = Acc.Muted)
                Spacer(Modifier.weight(1f))
                Text("审计费折扣 ${ChkCenter.disc}", fontSize = 12.sp, color = Acc.Muted)
            }

            Segmented(
                items = listOf("省级 86.8%" to "prov", "武汉市级 90%" to "wuhan"),
                selected = region,
                onSelect = { ChkCenter.useRegion(it) },
            )

            Column(verticalArrangement = Arrangement.spacedBy(3.dp)) {
                TierLine(region, "prov", "省级 86.8%", 0.868)
                TierLine(region, "wuhan", "武汉市级 90%", 0.9)
                Text(
                    "切换后「收费折扣」自动同步，实际折扣不同可在「参数修改」中手工调整",
                    fontSize = 10.sp,
                    color = Acc.Muted2,
                )
            }

            Row(verticalAlignment = Alignment.CenterVertically) {
                Row(
                    Modifier
                        .clip(CircleShape)
                        .background(Acc.Brand.copy(alpha = 0.10f))
                        .clickable { onParams() }
                        .padding(horizontal = 12.dp, vertical = 7.dp),
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    Text("◉", fontSize = 11.sp, color = Acc.Brand)
                    Spacer(Modifier.width(5.dp))
                    Text("参数", fontSize = 12.sp, fontWeight = FontWeight.Medium, color = Acc.Brand)
                }
                Spacer(Modifier.width(8.dp))
                Text(
                    "容差 ${ChkCenter.amt} / ${ChkCenter.fee} 元 · 基本费率 ${ChkCenter.basic} · 审减费率 ${ChkCenter.cut}",
                    fontSize = 11.sp,
                    color = Acc.Muted2,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                )
            }
        }
    }
}

@Composable
private fun TierLine(current: String, id: String, name: String, def: Double) {
    val on = current == id
    val d = tierDiscount(current, id, def)
    val base = ChkNum.raw(ChkCenter.minFee) ?: 1500.0
    val text = if (base <= 0) {
        "$name：未设最低收费（填 0），按公式测算"
    } else {
        "$name：最低收费 ${ChkNum.fee(base)}×${ChkNum.pct(d)}＝${ChkNum.money(base * d)} 元"
    }
    Row(verticalAlignment = Alignment.Top) {
        Box(Modifier.padding(top = 5.dp, end = 5.dp)) {
            Box(
                Modifier
                    .size(5.dp)
                    .clip(CircleShape)
                    .background(if (on) Acc.Brand else Color.Transparent),
            )
        }
        Text(
            text,
            fontSize = 12.sp,
            fontWeight = if (on) FontWeight.SemiBold else FontWeight.Normal,
            color = if (on) Acc.Brand else Acc.Muted,
        )
    }
}

private fun tierDiscount(current: String, id: String, def: Double): Double {
    if (id != current) return def
    val t = ChkCenter.disc.replace("%", "").replace(",", "").trim()
    val v = t.toDoubleOrNull() ?: return def
    if (v <= 0) return def
    return if (ChkCenter.disc.contains("%") || v > 1) v / 100 else v
}

@Composable
private fun Segmented(items: List<Pair<String, String>>, selected: String, onSelect: (String) -> Unit) {
    Row(
        Modifier
            .fillMaxWidth()
            .clip(CircleShape)
            .background(Color(0xFFEDEFF4))
            .padding(3.dp),
    ) {
        items.forEach { (label, key) ->
            val on = key == selected
            Box(
                Modifier
                    .weight(1f)
                    .height(36.dp)
                    .clip(CircleShape)
                    .background(if (on) Color.White else Color.Transparent)
                    .clickable { onSelect(key) },
                contentAlignment = Alignment.Center,
            ) {
                Text(
                    label,
                    fontSize = 13.sp,
                    fontWeight = if (on) FontWeight.SemiBold else FontWeight.Normal,
                    color = if (on) Acc.Ink else Acc.Muted,
                )
            }
        }
    }
}

// MARK: 提示行

@Composable
private fun NoticeRow(text: String, color: Color, icon: String) {
    Row(
        Modifier
            .fillMaxWidth()
            .clip(RoundedCornerShape(16.dp))
            .background(color.copy(alpha = 0.10f))
            .padding(14.dp),
    ) {
        Text(icon, fontSize = 14.sp, fontWeight = FontWeight.Bold, color = color)
        Spacer(Modifier.width(10.dp))
        Text(text, fontSize = 13.sp, color = Acc.Ink, lineHeight = 19.sp)
    }
}

// MARK: 选表卡（虚线框）

@Composable
private fun PickCard(hasRuns: Boolean, onClick: () -> Unit) {
    Box(
        Modifier
            .fillMaxWidth()
            .clip(RoundedCornerShape(22.dp))
            .background(
                Brush.linearGradient(
                    listOf(Color.White.copy(alpha = 0.86f), Color(0xFFEEF5FF).copy(alpha = 0.72f)),
                ),
            )
            .clickable { onClick() },
    ) {
        Canvas(Modifier.fillMaxSize()) {
            val stroke = Stroke(
                width = 1.4.dp.toPx(),
                pathEffect = PathEffect.dashPathEffect(floatArrayOf(6.dp.toPx(), 5.dp.toPx()), 0f),
            )
            val r = 22.dp.toPx()
            drawRoundRect(
                color = Acc.Brand.copy(alpha = 0.32f),
                size = Size(size.width - stroke.width, size.height - stroke.width),
                topLeft = Offset(stroke.width / 2, stroke.width / 2),
                cornerRadius = androidx.compose.ui.geometry.CornerRadius(r, r),
                style = stroke,
            )
        }
        Column(
            Modifier
                .fillMaxWidth()
                .padding(vertical = 22.dp, horizontal = 16.dp),
            horizontalAlignment = Alignment.CenterHorizontally,
        ) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                Box(
                    Modifier
                        .size(42.dp)
                        .clip(RoundedCornerShape(13.dp))
                        .background(Acc.brandGradient),
                    contentAlignment = Alignment.Center,
                ) {
                    Text("⇧", fontSize = 18.sp, fontWeight = FontWeight.Bold, color = Color.White)
                }
                Spacer(Modifier.width(10.dp))
                Text(
                    if (hasRuns) "再核查一份" else "选择附表核查",
                    fontSize = 17.sp,
                    fontWeight = FontWeight.SemiBold,
                    color = Acc.Ink,
                )
            }
            Spacer(Modifier.height(10.dp))
            Text(
                "支持一次选多份 .xlsx / .xlsm / .xls\n解析在本机完成，成功后原文件自动保存到服务器",
                fontSize = 11.sp,
                color = Acc.Muted,
                textAlign = TextAlign.Center,
                lineHeight = 17.sp,
            )
        }
    }
}

// MARK: 核查工具

@Composable
private fun ToolsCard(onSend: () -> Unit, onReport: () -> Unit) {
    GlassCard(Modifier.fillMaxWidth(), corner = 22.dp) {
        Column(Modifier.padding(16.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
            Text("核查工具", fontSize = 15.sp, fontWeight = FontWeight.SemiBold, color = Acc.Ink)
            ToolRow("送审金额一致性", "读取附表送审合计，与线上金额逐项比对", "＝") { onSend() }
            ToolRow("一键生成报告", "选择核查记录，原生生成 Word 报告", "▤") { onReport() }
        }
    }
}

@Composable
private fun ToolRow(title: String, subtitle: String, icon: String, onClick: () -> Unit) {
    Row(
        Modifier
            .fillMaxWidth()
            .clickable { onClick() }
            .padding(vertical = 4.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Box(Modifier.width(26.dp), contentAlignment = Alignment.Center) {
            Text(icon, fontSize = 15.sp, color = Acc.Brand)
        }
        Spacer(Modifier.width(12.dp))
        Column(Modifier.weight(1f)) {
            Text(title, fontSize = 14.sp, fontWeight = FontWeight.Medium, color = Acc.Ink)
            Text(subtitle, fontSize = 11.sp, color = Acc.Muted, lineHeight = 16.sp)
        }
        Text("›", fontSize = 18.sp, color = Acc.Muted2)
    }
}

// MARK: 核查中

@Composable
private fun BusyCard() {
    GlassCard(Modifier.fillMaxWidth(), corner = 18.dp) {
        Row(Modifier.padding(16.dp), verticalAlignment = Alignment.CenterVertically) {
            androidx.compose.material3.CircularProgressIndicator(
                modifier = Modifier.size(32.dp),
                strokeWidth = 3.dp,
                color = Acc.Brand,
            )
            Spacer(Modifier.width(14.dp))
            Column {
                Text(
                    ChkCenter.status.ifEmpty { "核查中…" },
                    fontSize = 14.sp,
                    fontWeight = FontWeight.Medium,
                    color = Acc.Ink,
                )
                Text("解析工作表 → 9 组判定 → 生成结论", fontSize = 11.sp, color = Acc.Muted)
            }
        }
    }
}

// MARK: 结果卡

@Composable
private fun RunCard(run: ChkCenter.Run, onExportWord: () -> Unit, onExportSrc: () -> Unit) {
    var showProbs by remember { mutableStateOf(false) }
    GlassCard(Modifier.fillMaxWidth(), corner = 22.dp) {
        Column(Modifier.padding(16.dp), verticalArrangement = Arrangement.spacedBy(12.dp)) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                Text(
                    if (run.pass) "通过" else "不通过",
                    fontSize = 16.sp,
                    fontWeight = FontWeight.Bold,
                    color = if (run.pass) Color(0xFF1F9D55) else Color(0xFFD33A3A),
                    modifier = Modifier
                        .clip(CircleShape)
                        .background((if (run.pass) Color(0xFF1F9D55) else Color(0xFFD33A3A)).copy(alpha = 0.12f))
                        .padding(horizontal = 10.dp, vertical = 4.dp),
                )
                Spacer(Modifier.weight(1f))
                if (run.verdict.isNotEmpty()) {
                    Text(
                        "${run.probCount} 项问题",
                        fontSize = 13.sp,
                        fontWeight = FontWeight.Medium,
                        color = if (run.probCount > 0) Color(0xFFD33A3A) else Acc.Muted2,
                    )
                    Spacer(Modifier.width(8.dp))
                }
                Text(
                    "✕",
                    fontSize = 13.sp,
                    color = Acc.Muted2,
                    modifier = Modifier
                        .clip(CircleShape)
                        .clickable { ChkCenter.clearRun(run) }
                        .padding(6.dp),
                )
            }
            Text(run.name, fontSize = 12.sp, color = Acc.Muted, maxLines = 2, overflow = TextOverflow.Ellipsis)
            if (run.firstName.isNotEmpty()) {
                Text(
                    ChkCenter.displayName(run.firstName, run.projTotal),
                    fontSize = 13.sp,
                    fontWeight = FontWeight.Medium,
                    color = Acc.Ink,
                    maxLines = 2,
                    overflow = TextOverflow.Ellipsis,
                )
            }
            Row(horizontalArrangement = Arrangement.spacedBy(14.dp)) {
                Stat("项目", "${run.failProjects}/${run.projTotal}")
                Stat("检查项", "${run.itemsAll - run.itemsFailAll}/${run.itemsAll}")
                Stat("通过率", run.rateText)
            }
            if (run.origin.isNotEmpty()) {
                Text("原表自检：${run.origin}", fontSize = 11.sp, color = Acc.Muted2)
            }
            if (run.itemsAll > 0) {
                val ratio = ((run.itemsAll - run.itemsFailAll).toFloat() / run.itemsAll).coerceIn(0f, 1f)
                Box(
                    Modifier
                        .fillMaxWidth()
                        .height(7.dp)
                        .clip(CircleShape)
                        .background(Color(0xFFD33A3A).copy(alpha = 0.18f)),
                ) {
                    Box(
                        Modifier
                            .fillMaxWidth(ratio)
                            .height(7.dp)
                            .clip(CircleShape)
                            .background(Color(0xFF1F9D55).copy(alpha = 0.75f)),
                    )
                }
            }
            // 九组判定
            Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                run.groups.chunked(3).forEach { line ->
                    Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                        line.forEach { g -> GroupCell(g, Modifier.weight(1f)) }
                        repeat(3 - line.size) { Spacer(Modifier.weight(1f)) }
                    }
                }
            }
            if (run.probs.isNotEmpty()) {
                Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                    Row(
                        Modifier
                            .fillMaxWidth()
                            .clickable { showProbs = !showProbs },
                        verticalAlignment = Alignment.CenterVertically,
                    ) {
                        Text("问题清单", fontSize = 13.sp, fontWeight = FontWeight.SemiBold, color = Acc.Ink)
                        Spacer(Modifier.width(6.dp))
                        Text(
                            "${run.probs.size}",
                            fontSize = 11.sp,
                            fontWeight = FontWeight.Bold,
                            color = Color(0xFFD33A3A),
                            modifier = Modifier
                                .clip(CircleShape)
                                .background(Color(0xFFD33A3A).copy(alpha = 0.12f))
                                .padding(horizontal = 6.dp, vertical = 1.dp),
                        )
                        Spacer(Modifier.weight(1f))
                        Text(if (showProbs) "⌃" else "⌄", fontSize = 12.sp, color = Acc.Muted2)
                    }
                    if (showProbs) {
                        run.probs.forEach { p -> ProbRow(p) }
                    }
                }
            }
            if (run.issues.isNotEmpty()) {
                Column(verticalArrangement = Arrangement.spacedBy(6.dp)) {
                    Text("表级问题 ${run.issues.size}", fontSize = 13.sp, fontWeight = FontWeight.SemiBold, color = Acc.Ink)
                    run.issues.forEach { it ->
                        Column {
                            Text("${it.sheet} · ${it.type}", fontSize = 11.sp, fontWeight = FontWeight.Medium, color = Color(0xFFD33A3A))
                            if (it.detail.isNotEmpty()) {
                                Text(it.detail, fontSize = 11.sp, color = Acc.Muted, lineHeight = 16.sp)
                            }
                        }
                    }
                }
            }
            if (run.risks.isNotEmpty()) {
                Column(verticalArrangement = Arrangement.spacedBy(6.dp)) {
                    Text("风险提示 ${run.risks.size}", fontSize = 13.sp, fontWeight = FontWeight.SemiBold, color = Acc.Ink)
                    run.risks.forEach { r ->
                        Row {
                            Text("!", fontSize = 11.sp, color = Color(0xFFE08A1E))
                            Spacer(Modifier.width(6.dp))
                            Text(r.text, fontSize = 11.sp, color = Acc.Muted, lineHeight = 16.sp)
                        }
                    }
                }
            }
            Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                Box(
                    Modifier
                        .weight(1f)
                        .height(38.dp)
                        .clip(RoundedCornerShape(12.dp))
                        .background(Acc.brandGradient)
                        .clickable { onExportWord() },
                    contentAlignment = Alignment.Center,
                ) {
                    Text("导出 Word", fontSize = 12.sp, fontWeight = FontWeight.Medium, color = Color.White)
                }
                Box(
                    Modifier
                        .weight(1f)
                        .height(38.dp)
                        .clip(RoundedCornerShape(12.dp))
                        .background(Acc.Brand.copy(alpha = 0.12f))
                        .clickable { onExportSrc() },
                    contentAlignment = Alignment.Center,
                ) {
                    Text("导出原件", fontSize = 12.sp, fontWeight = FontWeight.Medium, color = Acc.Brand)
                }
            }
        }
    }
}

@Composable
private fun Stat(label: String, value: String) {
    Column {
        Text(label, fontSize = 10.sp, color = Acc.Muted)
        Text(value, fontSize = 14.sp, fontWeight = FontWeight.SemiBold, color = Acc.Ink)
    }
}

@Composable
private fun GroupCell(g: ChkCenter.GroupStat, modifier: Modifier = Modifier) {
    val bad = g.fail > 0
    val color = if (bad) Color(0xFFD33A3A) else Color(0xFF1F9D55)
    Column(
        modifier
            .clip(RoundedCornerShape(12.dp))
            .background(color.copy(alpha = 0.06f))
            .padding(vertical = 8.dp, horizontal = 4.dp),
        horizontalAlignment = Alignment.CenterHorizontally,
    ) {
        Text("${g.id}", fontSize = 11.sp, fontWeight = FontWeight.Bold, color = color)
        Box(Modifier.height(26.dp), contentAlignment = Alignment.Center) {
            Text(
                g.name,
                fontSize = 9.sp,
                color = Acc.Muted,
                textAlign = TextAlign.Center,
                maxLines = 2,
                overflow = TextOverflow.Ellipsis,
            )
        }
        Text(
            if (bad) "${g.fail}/${g.total}" else "${g.total}",
            fontSize = 11.sp,
            fontWeight = FontWeight.Medium,
            color = if (bad) color else Acc.Muted,
        )
    }
}

@Composable
private fun ProbRow(p: ChkCenter.Prob) {
    Column(Modifier.padding(vertical = 2.dp), verticalArrangement = Arrangement.spacedBy(3.dp)) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            Text(
                p.groupName,
                fontSize = 10.sp,
                fontWeight = FontWeight.Medium,
                color = Color(0xFFD33A3A),
                modifier = Modifier
                    .clip(CircleShape)
                    .background(Color(0xFFD33A3A).copy(alpha = 0.10f))
                    .padding(horizontal = 6.dp, vertical = 1.dp),
            )
            if (p.code.isNotEmpty()) {
                Spacer(Modifier.width(6.dp))
                Text(p.code, fontSize = 10.sp, fontFamily = FontFamily.Monospace, color = Acc.Muted)
            }
        }
        Text(p.item, fontSize = 13.sp, fontWeight = FontWeight.Medium, color = Acc.Ink)
        if (p.detail.isNotEmpty()) {
            Text(p.detail, fontSize = 11.sp, color = Acc.Muted, lineHeight = 16.sp)
        }
    }
}

// MARK: 核查记录卡

@Composable
private fun HistorySection(
    onOpenAll: () -> Unit,
    onView: (com.acc.tb.web.ChkStore.HistRow) -> Unit,
    onExportWord: (com.acc.tb.web.ChkStore.HistRow) -> Unit,
    onExportSrc: (com.acc.tb.web.ChkStore.HistRow) -> Unit,
    onDelete: (com.acc.tb.web.ChkStore.HistRow) -> Unit,
) {
    GlassCard(Modifier.fillMaxWidth(), corner = 22.dp) {
        Column(Modifier.padding(16.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                Text("核查记录", fontSize = 14.sp, fontWeight = FontWeight.SemiBold, color = Acc.Ink)
                if (ChkCenter.histLoading) {
                    Spacer(Modifier.width(6.dp))
                    androidx.compose.material3.CircularProgressIndicator(
                        modifier = Modifier.size(12.dp),
                        strokeWidth = 1.5.dp,
                        color = Acc.Brand,
                    )
                }
                Spacer(Modifier.weight(1f))
                Row(Modifier.clickable { onOpenAll() }, verticalAlignment = Alignment.CenterVertically) {
                    Text("全部 ${ChkCenter.history.size} 条", fontSize = 12.sp, color = Acc.Brand)
                    Text(" ›", fontSize = 12.sp, color = Acc.Brand)
                }
            }
            val rows = ChkCenter.history.take(4)
            if (rows.isEmpty()) {
                Text(
                    if (ChkCenter.histLoading) "正在读取…" else "还没有核查记录，选一份附表开始",
                    fontSize = 12.sp,
                    color = Acc.Muted,
                    modifier = Modifier.fillMaxWidth().padding(vertical = 14.dp),
                )
            } else {
                rows.forEachIndexed { i, row ->
                    HistRowView(row, onView = { onView(row) }, onExportWord = { onExportWord(row) }, onExportSrc = { onExportSrc(row) }, onDelete = { onDelete(row) })
                    if (i != rows.lastIndex) Divider(color = Acc.Border.copy(alpha = 0.5f))
                }
            }
        }
    }
}

/** 单条核查记录（对应 iOS HistRowView：圆点 + 标题 + 元信息 + ⋯ 菜单） */
@Composable
fun HistRowView(
    row: com.acc.tb.web.ChkStore.HistRow,
    onView: () -> Unit,
    onExportWord: () -> Unit,
    onExportSrc: () -> Unit,
    onDelete: () -> Unit,
    selected: Boolean? = null,
) {
    var menu by remember { mutableStateOf(false) }
    Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
        Row(
            Modifier
                .weight(1f)
                .clickable { onView() },
            verticalAlignment = Alignment.CenterVertically,
        ) {
            if (selected != null) {
                Text(
                    if (selected) "◉" else "○",
                    fontSize = 16.sp,
                    color = if (selected) Acc.Brand else Acc.Muted2,
                )
                Spacer(Modifier.width(10.dp))
            } else {
                Box(
                    Modifier
                        .size(7.dp)
                        .clip(CircleShape)
                        .background(if (row.pass) Color(0xFF1F9D55) else Color(0xFFD33A3A)),
                )
                Spacer(Modifier.width(10.dp))
            }
            Column(Modifier.weight(1f)) {
                Text(
                    row.displayName,
                    fontSize = 13.sp,
                    fontWeight = FontWeight.Medium,
                    color = Acc.Ink,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                )
                Text(
                    "${row.timeText} · ${row.projTotal} 个项目 · ${row.probCount} 项问题 · ${row.codeCount} 个编码",
                    fontSize = 10.sp,
                    color = Acc.Muted,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                )
            }
        }
        if (selected == null) {
            Box {
                Text(
                    "⋯",
                    fontSize = 16.sp,
                    color = Acc.Muted2,
                    modifier = Modifier
                        .clip(CircleShape)
                        .clickable { menu = true }
                        .padding(horizontal = 8.dp, vertical = 4.dp),
                )
                DropdownMenu(expanded = menu, onDismissRequest = { menu = false }) {
                    DropdownMenuItem(text = { Text("查看问题清单", fontSize = 13.sp) }, onClick = { menu = false; onView() })
                    DropdownMenuItem(text = { Text("导出 Word", fontSize = 13.sp) }, onClick = { menu = false; onExportWord() })
                    DropdownMenuItem(text = { Text("导出原件", fontSize = 13.sp) }, onClick = { menu = false; onExportSrc() })
                    DropdownMenuItem(text = { Text("删除这条记录", fontSize = 13.sp, color = Acc.Danger) }, onClick = { menu = false; onDelete() })
                }
            }
        }
    }
}

internal fun queryName(ctx: Context, uri: Uri): String {
    var name = uri.lastPathSegment ?: "附表.xlsx"
    try {
        ctx.contentResolver.query(uri, arrayOf(OpenableColumns.DISPLAY_NAME), null, null, null)?.use { c ->
            if (c.moveToFirst()) {
                val idx = c.getColumnIndex(OpenableColumns.DISPLAY_NAME)
                if (idx >= 0) {
                    val v = c.getString(idx)
                    if (!v.isNullOrBlank()) name = v
                }
            }
        }
    } catch (_: Exception) {
    }
    return name
}

package com.acc.tb.ui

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
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Divider
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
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
import com.acc.tb.chk.ChkCenter
import com.acc.tb.data.AccCat
import com.acc.tb.data.FileStore
import com.acc.tb.rep.ZipWrite
import com.acc.tb.web.ChkStore
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext

/** 核查记录全列表（对齐 iOS ChkHistoryView）：选择模式、批量删除、打包下载 ZIP */
@Composable
fun ChkHistoryScreen(onClose: () -> Unit) {
    val ctx = LocalContext.current
    val scope = rememberCoroutineScope()
    var selMode by remember { mutableStateOf(false) }
    var sel by remember { mutableStateOf<Set<Double>>(emptySet()) }
    var pending by remember { mutableStateOf<ChkStore.HistRow?>(null) }
    var batchDel by remember { mutableStateOf(false) }

    LaunchedEffect(Unit) {
        ChkCenter.loadHistory()
        ChkCenter.loadSrcFiles()
    }

    val rows = ChkCenter.history
    val selRows = rows.filter { sel.contains(it.ts) }

    Column(Modifier.fillMaxSize().background(Acc.pageStops[0])) {
        Box(
            Modifier
                .fillMaxWidth()
                .statusBarsPadding()
                .padding(horizontal = 12.dp, vertical = 10.dp),
            contentAlignment = Alignment.Center,
        ) {
            Text(
                if (selMode) "已选 ${sel.size} 条" else "核查记录",
                fontSize = 16.sp,
                fontWeight = FontWeight.SemiBold,
                color = Acc.Ink,
            )
            if (selMode) {
                Text(
                    if (rows.isNotEmpty() && sel.size == rows.size) "取消全选" else "全选",
                    fontSize = 14.sp,
                    color = Acc.Brand,
                    modifier = Modifier.align(Alignment.CenterStart).clip(RoundedCornerShape(50)).clickable {
                        sel = if (rows.isNotEmpty() && sel.size == rows.size) emptySet() else rows.map { it.ts }.toSet()
                    }.padding(horizontal = 8.dp, vertical = 6.dp),
                )
            }
            Text(
                if (selMode) "完成" else "选择",
                fontSize = 14.sp,
                fontWeight = FontWeight.Medium,
                color = Acc.Brand,
                modifier = Modifier.align(Alignment.CenterEnd).clickable {
                    if (selMode) {
                        selMode = false
                        sel = emptySet()
                    } else {
                        ChkCenter.loadSrcFiles()
                        selMode = true
                    }
                }.padding(horizontal = 8.dp, vertical = 6.dp),
            )
        }
        Divider(color = Acc.Border.copy(alpha = 0.5f))

        LazyColumn(
            Modifier.weight(1f),
            contentPadding = PaddingValues(horizontal = 12.dp, vertical = 10.dp),
            verticalArrangement = Arrangement.spacedBy(8.dp),
        ) {
            if (rows.isEmpty()) {
                item {
                    Text(
                        if (ChkCenter.histLoading) "正在读取核查记录…" else "还没有核查记录",
                        fontSize = 13.sp,
                        color = Acc.Muted,
                        modifier = Modifier.padding(16.dp),
                    )
                }
            }
            items(rows.size) { i ->
                val row = rows[i]
                GlassCard(Modifier.fillMaxWidth(), corner = 14.dp) {
                    Box(Modifier.padding(horizontal = 12.dp, vertical = 10.dp)) {
                        if (selMode) {
                            Row(
                                Modifier
                                    .fillMaxWidth()
                                    .clickable {
                                        sel = if (sel.contains(row.ts)) sel - row.ts else sel + row.ts
                                    },
                                verticalAlignment = Alignment.CenterVertically,
                            ) {
                                Text(
                                    if (sel.contains(row.ts)) "◉" else "○",
                                    fontSize = 17.sp,
                                    color = if (sel.contains(row.ts)) Acc.Brand else Acc.Muted2,
                                )
                                Spacer(Modifier.width(10.dp))
                                Column {
                                    Text(
                                        row.displayName,
                                        fontSize = 13.sp,
                                        color = Acc.Ink,
                                        maxLines = 1,
                                        overflow = TextOverflow.Ellipsis,
                                    )
                                    Text(
                                        "${row.timeText} · ${row.verdict} · ${row.projTotal} 个项目",
                                        fontSize = 11.sp,
                                        color = Acc.Muted,
                                    )
                                }
                            }
                        } else {
                            HistRowView(
                                row = row,
                                onView = { ChkCenter.loadDetail(row.idx) },
                                onExportWord = { ChkCenter.loadDetail(row.idx); ChkCenter.exportRecordWord(row) },
                                onExportSrc = { ChkCenter.exportSrc(row) },
                                onDelete = { pending = row },
                            )
                        }
                    }
                }
            }
        }

        // 底部条：导出中提示 / 选择模式的批量操作
        if (ChkCenter.exporting) {
            Column(
                Modifier
                    .fillMaxWidth()
                    .background(Color.White.copy(alpha = 0.9f))
                    .navigationBarsPadding()
                    .padding(12.dp),
                horizontalAlignment = Alignment.CenterHorizontally,
            ) {
                Text(
                    ChkCenter.exportNote.ifEmpty { "正在下载附表原件…" },
                    fontSize = 12.sp,
                    color = Acc.Muted,
                )
            }
        } else if (selMode) {
            Row(
                Modifier
                    .fillMaxWidth()
                    .background(Color.White.copy(alpha = 0.9f))
                    .navigationBarsPadding()
                    .padding(horizontal = 12.dp, vertical = 8.dp),
                horizontalArrangement = Arrangement.spacedBy(10.dp),
            ) {
                Box(
                    Modifier
                        .weight(1f)
                        .height(42.dp)
                        .clip(RoundedCornerShape(12.dp))
                        .background(if (sel.isEmpty()) Acc.Brand.copy(alpha = 0.3f) else Acc.Brand.copy(alpha = 0.14f))
                        .clickable(enabled = sel.isNotEmpty()) {
                            val picked = selRows
                            ChkCenter.exportSrcZip(picked) { ok ->
                                ChkCenter.toast = if (ok) "已打包：核查原件.zip（文件管理 · 压缩包）" else "打包失败：服务器上没找到原件"
                            }
                        },
                    contentAlignment = Alignment.Center,
                ) {
                    Text(
                        "打包下载（ZIP）",
                        fontSize = 13.sp,
                        fontWeight = FontWeight.Medium,
                        color = if (sel.isEmpty()) Acc.Muted2 else Acc.Brand,
                    )
                }
                Box(
                    Modifier
                        .weight(1f)
                        .height(42.dp)
                        .clip(RoundedCornerShape(12.dp))
                        .background(if (sel.isEmpty()) Color(0xFFE5E7EB) else Color(0xFFFDECEC))
                        .clickable(enabled = sel.isNotEmpty()) { batchDel = true },
                    contentAlignment = Alignment.Center,
                ) {
                    Text(
                        "删除（${sel.size}）",
                        fontSize = 13.sp,
                        fontWeight = FontWeight.Medium,
                        color = if (sel.isEmpty()) Acc.Muted2 else Acc.Danger,
                    )
                }
            }
        }
    }

    pending?.let { row ->
        AccSheetDialog(
            onDismissRequest = { pending = null },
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
                    pending = null
                    ChkCenter.deleteRecord(row)
                    ChkCenter.toast = "已删除这条记录"
                }) { Text("删除", color = Acc.Danger) }
            },
            dismissButton = { TextButton(onClick = { pending = null }) { Text("取消") } },
        )
    }

    if (batchDel) {
        AccSheetDialog(
            onDismissRequest = { batchDel = false },
            title = { Text("删除 ${sel.size} 条记录") },
            text = {
                Text(
                    "确定删除已勾选的 ${sel.size} 条记录？\n\n本机会同时删除，并同步删除服务器上的这些记录；附表原件不删，仍可导出。",
                    fontSize = 13.sp,
                )
            },
            confirmButton = {
                TextButton(onClick = {
                    val picked = selRows
                    batchDel = false
                    sel = emptySet()
                    selMode = false
                    ChkCenter.deleteRecords(picked)
                    ChkCenter.toast = "已删除 ${picked.size} 条记录"
                }) { Text("删除", color = Acc.Danger) }
            },
            dismissButton = { TextButton(onClick = { batchDel = false }) { Text("取消") } },
        )
    }
}

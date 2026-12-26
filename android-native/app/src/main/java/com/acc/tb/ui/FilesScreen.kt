package com.acc.tb.ui

import android.content.Context
import android.content.Intent
import android.net.Uri
import android.webkit.MimeTypeMap
import android.widget.Toast
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.LazyRow
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.foundation.rememberScrollState
import androidx.compose.material3.Divider
import androidx.compose.material3.Icon
import androidx.compose.material3.Switch
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.core.content.FileProvider
import com.acc.tb.data.AccCat
import com.acc.tb.data.AccFile
import com.acc.tb.data.FileStore
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale

/** 文件管理（对齐 iOS FilesView：分类 + 列表 + 预览/另存/删除/清空） */
@Composable
fun FilesScreen(top: @Composable () -> Unit = {}, onImmersive: (Boolean) -> Unit = {}) {
    val ctx = LocalContext.current
    var catIndex by remember { mutableIntStateOf(0) }
    val cats = AccCat.entries
    val cat = cats[catIndex]
    var tick by remember { mutableIntStateOf(0) }
    var confirmAll by remember { mutableStateOf(false) }
    var note by remember { mutableStateOf("") }
    var actionFor by remember { mutableStateOf<AccFile?>(null) }
    var pendingSave by remember { mutableStateOf<AccFile?>(null) }
    var preview by remember { mutableStateOf<AccFile?>(null) }

    // 预览页打开时藏底栏（预览页自带底部工具栏，浮岛压上去会挡按钮）
    androidx.compose.runtime.LaunchedEffect(preview) { onImmersive(preview != null) }

    val items = remember(catIndex, tick) { FileStore.list(ctx, cat) }
    val total = remember(tick) { cats.sumOf { FileStore.list(ctx, it).size.toLong() } }

    val createDoc = rememberLauncherForActivityResult(ActivityResultContracts.CreateDocument("*/*")) { uri ->
        val f = pendingSave
        pendingSave = null
        if (uri == null || f == null) return@rememberLauncherForActivityResult
        val data = FileStore.read(ctx, f)
        if (data == null) {
            note = "读取失败，可能不是本账号保存的文件"
            return@rememberLauncherForActivityResult
        }
        val ok = runCatching {
            ctx.contentResolver.openOutputStream(uri)?.use { it.write(data) }
        }.isSuccess
        note = if (ok) "已另存为：" + f.name else "另存为失败"
    }

    val pv = preview
    if (pv != null) {
        // 预览是覆盖在「文件管理」上的整页视图，不是根页：系统返回/侧滑必须先退回文件列表。
        // 不接这个 BackHandler 的话，返回事件会冒到 RootScreen 那一层，直接切回「附表核查」。
        androidx.activity.compose.BackHandler { preview = null }
        // 读文件 + 解析都交给预览页自己在后台线程做，这里不再同步读整个文件（大包会卡住主线程）
        OfficePreviewPage(
            name = pv.name,
            onBack = { preview = null },
            onOpenOther = { openFile(ctx, pv) },
            load = { FileStore.read(ctx, pv) },
        )
        return
    }

    LazyColumn(
        Modifier.fillMaxSize(),
        verticalArrangement = Arrangement.spacedBy(10.dp),
        contentPadding = androidx.compose.foundation.layout.PaddingValues(
            start = 16.dp, end = 16.dp, top = 8.dp, bottom = 96.dp,
        ),
    ) {
        // 大标题当列表首项，随页面上滑（对齐 iOS）
        item { top() }
        item {
            GlassCard(Modifier.fillMaxWidth()) {
                Column(Modifier.padding(14.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
                    // 标题已由外层大标题栏给（跟着滚动），卡片里只留文件统计
                    Text(
                        "共 $total 个文件 · 本地加密存储（换设备不同步）",
                        fontSize = 11.sp, color = Acc.Muted2,
                    )
                    // 5 个分类平铺一屏：等宽分段控件（外层浅品牌底，选中格浮起白底），不再横向滚动
                    Row(
                        modifier = Modifier
                            .fillMaxWidth()
                            .clip(RoundedCornerShape(16.dp))
                            .background(Acc.Brand.copy(alpha = 0.06f))
                            .padding(3.dp),
                        horizontalArrangement = Arrangement.spacedBy(2.dp),
                    ) {
                        cats.forEach { c ->
                            val active = c == cat
                            val count = remember(c, tick) { FileStore.list(ctx, c).size }
                            Column(
                                horizontalAlignment = Alignment.CenterHorizontally,
                                verticalArrangement = Arrangement.Center,
                                modifier = Modifier
                                    .weight(1f)
                                    .clip(RoundedCornerShape(13.dp))
                                    .then(
                                        if (active) {
                                            Modifier
                                                .background(Acc.Surface)
                                                .border(1.dp, Acc.Brand.copy(alpha = 0.16f), RoundedCornerShape(13.dp))
                                        } else {
                                            Modifier
                                        },
                                    )
                                    .clickable {
                                        catIndex = cats.indexOf(c)
                                        note = ""
                                    }
                                    .padding(vertical = 6.dp),
                            ) {
                                Text(
                                    c.label,
                                    fontSize = 11.5.sp,
                                    maxLines = 1,
                                    fontWeight = if (active) FontWeight.SemiBold else FontWeight.Normal,
                                    color = if (active) Acc.Brand else Acc.Muted,
                                )
                                Text(
                                    "$count",
                                    fontSize = 10.sp,
                                    fontWeight = FontWeight.SemiBold,
                                    color = if (active) Acc.Brand else Acc.Muted2,
                                )
                            }
                        }
                    }
                    Text(hint(cat), fontSize = 11.sp, color = Acc.Muted2, lineHeight = 17.sp)
                    Text(
                        "共 ${items.size} 个 · 占用 " + FileStore.fmt(FileStore.totalSize(ctx, cat)),
                        fontSize = 11.sp, color = Acc.Muted2,
                    )
                }
            }
        }

        item {
            GlassCard(Modifier.fillMaxWidth()) {
                Column(Modifier.padding(14.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        Text("${cat.label}（${items.size}）", fontSize = 14.sp, fontWeight = FontWeight.SemiBold, color = Acc.Ink)
                        Spacer(Modifier.weight(1f))
                        if (items.isNotEmpty()) {
                            Text("清空", fontSize = 12.sp, color = Acc.Danger, modifier = Modifier.clickable { confirmAll = true })
                        }
                    }
                    if (items.isEmpty()) {
                        Text(emptyText(cat), fontSize = 12.sp, color = Acc.Muted2, lineHeight = 18.sp)
                    } else {
                        items.forEachIndexed { i, f ->
                            FileRow(f, onOpen = { preview = f }, onMenu = { actionFor = f })
                            if (i != items.lastIndex) Divider(color = Acc.Border.copy(alpha = 0.7f))
                        }
                    }
                    Text("点文件即可预览；行尾「⋯」可另存为或删除。", fontSize = 11.sp, color = Acc.Muted2)
                    if (note.isNotEmpty()) Text(note, fontSize = 12.sp, color = Acc.Ok, lineHeight = 18.sp)
                }
            }
        }

        // 管理与清理（对齐 iOS toolsCard）
        item {
            GlassCard(Modifier.fillMaxWidth()) {
                Column(Modifier.padding(14.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
                    if (note.isNotEmpty()) Text(note, fontSize = 12.sp, color = Acc.Ok)
                    if (cat == AccCat.Packages) {
                        Text(
                            "安装包只留在本机，装完可以在这里清空；换设备不会同步。",
                            fontSize = 11.sp, color = Acc.Muted2, lineHeight = 17.sp,
                        )
                    } else {
                        Text(
                            "文件都存在本机，加密保存；换设备不会同步。",
                            fontSize = 11.sp, color = Acc.Muted2, lineHeight = 17.sp,
                        )
                    }
                    Text(
                        "占用空间：合计 " + FileStore.fmt(FileStore.totalSize(ctx, cat)) + " · 全部 " +
                            FileStore.fmt(cats.sumOf { FileStore.totalSize(ctx, it) }),
                        fontSize = 11.sp, color = Acc.Muted2,
                    )
                }
            }
        }
    }

    confirmAll.let { show ->
        if (show) {
            AccSheetDialog(
                onDismissRequest = { confirmAll = false },
                title = { Text("清空" + cat.label, fontSize = 16.sp, color = Acc.Ink) },
                text = {
                    Text(
                        "会删掉「${cat.label}」里的 ${items.size} 个文件（" + FileStore.fmt(FileStore.totalSize(ctx, cat)) + "），删掉后不可恢复。",
                        fontSize = 13.sp, color = Acc.Muted, lineHeight = 19.sp,
                    )
                },
                confirmButton = {
                    TextButton(onClick = {
                        val n = FileStore.deleteAll(ctx, cat)
                        note = "已清理 $n 个文件"
                        tick++
                        confirmAll = false
                    }) { Text("清空", color = Acc.Danger) }
                },
                dismissButton = { TextButton(onClick = { confirmAll = false }) { Text("取消", color = Acc.Muted) } },
            )
        }
    }

    val f = actionFor
    if (f != null) {
        AccSheetDialog(
            onDismissRequest = { actionFor = null },
            title = { Text(f.name, fontSize = 15.sp, color = Acc.Ink) },
            text = {
                Column(verticalArrangement = Arrangement.spacedBy(2.dp)) {
                    DialogItem("预览") {
                        actionFor = null
                        preview = f
                    }
                    DialogItem("用其他应用打开") {
                        actionFor = null
                        openFile(ctx, f)
                    }
                    DialogItem("另存为 / 分享") {
                        actionFor = null
                        pendingSave = f
                        createDoc.launch(f.name)
                    }
                    DialogItem("删除", danger = true) {
                        FileStore.delete(f)
                        actionFor = null
                        tick++
                        note = "已删除：" + f.name
                    }
                }
            },
            confirmButton = {},
            dismissButton = { TextButton(onClick = { actionFor = null }) { Text("关闭", color = Acc.Muted) } },
        )
    }
}

@Composable
private fun DialogItem(text: String, danger: Boolean = false, onClick: () -> Unit) {
    Text(
        text,
        fontSize = 14.sp,
        color = if (danger) Acc.Danger else Acc.Ink,
        modifier = Modifier
            .fillMaxWidth()
            .clickable { onClick() }
            .padding(vertical = 11.dp),
    )
}

@Composable
private fun FileRow(f: AccFile, onOpen: () -> Unit, onMenu: () -> Unit) {
    val ctx = LocalContext.current
    Row(
        Modifier.fillMaxWidth().padding(vertical = 8.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Row(
            Modifier.weight(1f).clickable { onOpen() },
            verticalAlignment = Alignment.CenterVertically,
        ) {
            Text(symbol(f.ext), fontSize = 15.sp, modifier = Modifier.width(24.dp))
            Column {
                Text(f.name, fontSize = 12.sp, color = Acc.Ink, maxLines = 1, overflow = TextOverflow.Ellipsis)
                Text(f.sizeText + " · " + f.dateText, fontSize = 10.sp, color = Acc.Muted2)
            }
        }
        Text("⋯", fontSize = 18.sp, color = Acc.Muted2, modifier = Modifier.clickable { onMenu() }.padding(horizontal = 6.dp))
    }
}

private fun symbol(ext: String): String = when (ext) {
    "docx", "doc" -> "📄"
    "xlsx", "xls", "csv" -> "📊"
    "zip" -> "🗜"
    "apk", "ipa", "dmg" -> "📦"
    "pdf" -> "📕"
    else -> "📄"
}

private fun hint(c: AccCat): String = when (c) {
    AccCat.Checks -> "附表核查的问题清单、报告核对的核对结论（来源用蓝色小标签标在时间后面）"
    AccCat.Annex -> "附表原件：附表核查上传的、从服务器下载的原表"
    AccCat.Reports -> "一键生成报告产出的竣工结算审核报告"
    AccCat.Zips -> "一键生成报告勾选配套文件时打出的 zip（报告正文 + 接收函 / 回执 / 各表）"
    AccCat.Packages -> "App 内下载的更新安装包（apk）"
}

private fun emptyText(c: AccCat): String = when (c) {
    AccCat.Checks -> "还没有核查结果。附表核查导出的问题清单、报告核对导出的核对结论都会存到这里。"
    AccCat.Annex -> "还没有附表原件。附表核查上传的表会自动存一份，也可以在核查记录里下载原件。"
    AccCat.Reports -> "还没有生成过报告。一键生成报告后会自动存到「报告」里。"
    AccCat.Zips -> "还没有压缩包。一键生成报告里勾上任意配套文件再生成，正文和配套文件会一起打成一个 zip 存到这里。"
    AccCat.Packages -> "还没有下载过更新安装包。"
}

/** 预览：解密到 cache，用系统应用打开（对齐 iOS QuickLook） */
fun openFile(ctx: Context, f: AccFile) {
    val data = FileStore.read(ctx, f)
    if (data == null) {
        Toast.makeText(ctx, "读取失败，可能不是本账号保存的文件", Toast.LENGTH_SHORT).show()
        return
    }
    val tmp = FileStore.plainCopy(ctx, data, f.name) ?: run {
        Toast.makeText(ctx, "写入临时文件失败", Toast.LENGTH_SHORT).show()
        return
    }
    val uri: Uri = FileProvider.getUriForFile(ctx, ctx.packageName + ".files", tmp)
    val mime = MimeTypeMap.getSingleton().getMimeTypeFromExtension(f.ext)
        ?: "application/octet-stream"
    val intent = Intent(Intent.ACTION_VIEW).apply {
        setDataAndType(uri, mime)
        addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
        addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
    }
    try {
        ctx.startActivity(intent)
    } catch (e: Exception) {
        Toast.makeText(ctx, "没有能打开 ${f.ext} 的应用", Toast.LENGTH_SHORT).show()
    }
}

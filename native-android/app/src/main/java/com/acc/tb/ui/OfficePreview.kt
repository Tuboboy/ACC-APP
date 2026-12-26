package com.acc.tb.ui

import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.horizontalScroll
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
import androidx.compose.foundation.lazy.LazyRow
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.lazy.itemsIndexed
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.ArrowBack
import androidx.compose.material3.Divider
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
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
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.acc.tb.chk.JVal
import com.acc.tb.chk.XlsxWorkbook
import com.acc.tb.net.OfficeApi
import java.io.ByteArrayInputStream
import java.io.File
import java.util.zip.ZipInputStream
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext

/** docx / xlsx 的 App 内只读预览（对齐 iOS OfficePreview：不依赖系统 Office） */
object OfficeReader {

    private fun unzip(bytes: ByteArray): Map<String, ByteArray> {
        val out = LinkedHashMap<String, ByteArray>()
        runCatching {
            ZipInputStream(ByteArrayInputStream(bytes)).use { z ->
                while (true) {
                    val e = z.nextEntry ?: break
                    if (e.isDirectory) continue
                    out[e.name] = z.readBytes()
                }
            }
        }
        return out
    }

    /** docx → 段落文本（表格行用制表符拼成一行，保留空行）。
     *  用 indexOf 扫一遍就行：正则在这类 5MB+ 的 document.xml 上，debug 包单段要 10ms 级，
     *  几万段下来十几秒，用户看到的就是「卡死」。 */
    fun docxLines(bytes: ByteArray, limit: Int = Int.MAX_VALUE): List<String> {
        val files = unzip(bytes)
        val xml = files["word/document.xml"]?.let { String(it, Charsets.UTF_8) } ?: return emptyList()
        val lines = ArrayList<String>()
        var i = 0
        while (lines.size < limit) {
            val ps = xml.indexOf("<w:p", i)
            if (ps < 0) break
            val gt = xml.indexOf('>', ps)
            if (gt < 0) break
            if (gt > ps && xml[gt - 1] == '/') { i = gt + 1; continue }   // <w:p ... /> 自闭合
            val pe = xml.indexOf("</w:p>", gt)
            if (pe < 0) break
            val sb = StringBuilder()
            var j = gt + 1
            while (j < pe) {
                val ts = xml.indexOf("<w:t", j)
                if (ts < 0 || ts >= pe) break
                val tgt = xml.indexOf('>', ts)
                if (tgt < 0 || tgt >= pe) break
                if (tgt > ts && xml[tgt - 1] == '/') { j = tgt + 1; continue }
                val te = xml.indexOf("</w:t>", tgt)
                if (te < 0 || te > pe) break
                sb.append(unescape(xml.substring(tgt + 1, te)))
                j = te + 6
            }
            if (sb.isEmpty()) {
                // 段里只有制表符/换行时也保留：表格空行靠它撑高度
                if (xml.substring(gt + 1, pe).contains("<w:tab/>")) sb.append('\t')
            }
            lines.add(sb.toString())
            i = pe + 6
        }
        return lines
    }

    private fun unescape(s: String): String = s
        .replace("&lt;", "<")
        .replace("&gt;", ">")
        .replace("&quot;", "\"")
        .replace("&apos;", "'")
        .replace("&amp;", "&")

    /** xlsx → (工作表名列表, 每张表的行) */
    fun xlsx(bytes: ByteArray): Pair<List<String>, Map<String, List<List<JVal>>>> {
        val wb = XlsxWorkbook.parse(bytes)
        return wb.order to wb.sheets
    }

    fun cellText(v: JVal?): String = when (v) {
        null, is JVal.Null -> ""
        is JVal.Num -> JVal.numToString(v.v)
        is JVal.Str -> v.v
        is JVal.Bool -> if (v.v) "true" else "false"
    }
}

/** 预览解析结果：解析一律丢到后台线程，主线程只负责画 */
private sealed interface Pv {
    data object Parsing : Pv
    data object Failed : Pv

    /** Word 正在服务端转 PDF */
    data object Converting : Pv
    class Docx(val lines: List<String>) : Pv

    /** 已经拿到 PDF（Word 转出来的，或本来就是 PDF） */
    class Pdf(val file: File) : Pv

    /** docx 由端内 WebView + ooxml-pages 排版（不联网、不依赖服务器） */
    class Web(val file: File) : Pv
    class Xlsx(val data: Pair<List<String>, Map<String, List<List<JVal>>>>, val clipped: Int) : Pv
}

/** 预览最多渲染这么多行/段，超大报表不至于把内存和滚动拖垮 */
private const val PV_MAX_ROWS = 1500

/** 预览整页：标题栏 + 内容 */
@Composable
fun OfficePreviewPage(
    name: String,
    onBack: () -> Unit,
    onOpenOther: () -> Unit,
    load: suspend () -> ByteArray?,
) {
    val ctx = LocalContext.current
    val low = name.lowercase()
    val isXlsx = low.endsWith(".xlsx") || low.endsWith(".xls")
    val isDocx = low.endsWith(".docx") || low.endsWith(".doc")
    val isPdf = low.endsWith(".pdf")

    // 老实现是在组合里同步读文件 + 同步解析：每重组一次就把整个 docx/xlsx 重新解压解析一遍，
    // 生成报告那种几 MB 的包会直接把主线程卡死。改成读盘、解析都丢后台线程，且只做一次。
    var pv by remember(name) { mutableStateOf<Pv>(Pv.Parsing) }
    var bytes by remember(name) { mutableStateOf<ByteArray?>(null) }
    var textLines by remember(name) { mutableStateOf<List<String>?>(null) }
    var textMode by remember(name) { mutableStateOf(false) }
    var note by remember(name) { mutableStateOf("") }
    var zoomPage by remember(name) { mutableIntStateOf(-1) }
    var webFailed by remember(name) { mutableStateOf(false) }

    LaunchedEffect(name) {
        val raw = withContext(Dispatchers.IO) { runCatching { load() }.getOrNull() }
        bytes = raw
        if (raw == null) {
            pv = Pv.Failed
            return@LaunchedEffect
        }
        when {
            // 本来就是 PDF：直接按页渲染，不经过任何解析
            isPdf -> pv = pdfFileOf(ctx, raw)?.let { Pv.Pdf(it) } ?: Pv.Failed

            // .docx：先在端内排（ooxml-pages，本地分页、不联网、大文件也是一次排版就出首屏），
            // 端内排不了再退回纯文本；.doc 是老二进制格式端内排不了，仍走服务器转 PDF 那条路。
            isDocx && low.endsWith(".docx") -> {
                val src = withContext(Dispatchers.IO) { docxSourceFile(ctx, raw) }
                if (src != null) {
                    pv = Pv.Web(src)
                } else {
                    val lines = parseDocxText(raw)
                    textLines = lines
                    note = "文档写入缓存失败，改用纯文本预览"
                    pv = Pv.Docx(lines)
                }
            }

            // 老 .doc：优先站点转 PDF（真排版）；本地已有转换结果就直接用；失败退回纯文本
            isDocx -> {
                val sha = withContext(Dispatchers.Default) { OfficeApi.sha256(raw) }
                val cached = OfficeApi.localPdf(ctx, sha)
                if (cached != null) {
                    pv = Pv.Pdf(cached)
                    return@LaunchedEffect
                }
                pv = Pv.Converting
                val r = withContext(Dispatchers.IO) { OfficeApi.prepare(ctx, name, raw) }
                val made = OfficeApi.localPdf(ctx, sha)
                if (r.bytes != null && made != null) {
                    pv = Pv.Pdf(made)
                } else {
                    note = r.err
                    val lines = parseDocxText(raw)
                    textLines = lines
                    pv = Pv.Docx(lines)
                }
            }

            isXlsx -> withContext(Dispatchers.Default) {
                pv = runCatching {
                    val (order, sheets) = OfficeReader.xlsx(raw)
                    var clipped = 0
                    val cut = sheets.mapValues { (_, rows) ->
                        if (rows.size > PV_MAX_ROWS) {
                            clipped += rows.size - PV_MAX_ROWS
                            rows.take(PV_MAX_ROWS)
                        } else rows
                    }
                    Pv.Xlsx(order to cut, clipped)
                }.getOrElse { Pv.Failed }
            }

            else -> pv = Pv.Failed
        }
    }

    // 端内排版失败 → 回退纯文本（解析必须放协程里，不能卡在 WebView 的回调线程上）
    LaunchedEffect(webFailed) {
        if (webFailed) {
            val src = bytes
            if (src == null) {
                pv = Pv.Failed
            } else {
                val lines = parseDocxText(src)
                textLines = lines
                pv = Pv.Docx(lines)
            }
        }
    }

    // 转成 PDF 之后仍可以切回纯文本（复制文字、查关键词用）
    LaunchedEffect(textMode) {
        if (textMode && textLines == null) {
            bytes?.let { textLines = parseDocxText(it) }
        }
    }

    val pdfDoc = remember(pv, name) {
        (pv as? Pv.Pdf)?.let { runCatching { PdfDoc(it.file.absolutePath) }.getOrNull() }
    }
    DisposableEffect(pdfDoc) { onDispose { pdfDoc?.close() } }

    val showText = isDocx && (pv is Pv.Pdf || pv is Pv.Web) && textMode

    Column(Modifier.fillMaxSize()) {
        Row(
            Modifier.fillMaxWidth().padding(horizontal = 12.dp, vertical = 8.dp),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            Icon(
                Icons.AutoMirrored.Filled.ArrowBack, null, tint = Acc.Muted,
                modifier = Modifier.padding(end = 8.dp).clickable(onClick = onBack),
            )
            Text(
                name, fontSize = 13.sp, color = Acc.Ink, maxLines = 1, overflow = androidx.compose.ui.text.style.TextOverflow.Ellipsis,
                modifier = Modifier.weight(1f).padding(end = 6.dp),
            )
            if (isDocx && (pv is Pv.Pdf || pv is Pv.Web)) {
                Text(
                    if (textMode) "排版" else "文本",
                    fontSize = 11.sp,
                    color = Acc.Brand,
                    modifier = Modifier
                        .padding(end = 10.dp)
                        .clip(RoundedCornerShape(50))
                        .background(Acc.Brand.copy(alpha = 0.1f))
                        .clickable { textMode = !textMode;  }
                        .padding(horizontal = 9.dp, vertical = 4.dp),
                )
            }
            Text("用其他应用打开", fontSize = 11.sp, color = Acc.Brand, modifier = Modifier.clickable { onOpenOther() })
        }
        Box(Modifier.fillMaxSize()) {
            when {
                showText -> DocxPreview(textLines ?: emptyList())
                pv is Pv.Pdf -> PdfPagesList(pdfDoc, onOpenPage = { zoomPage = it })
                else -> when (val p = pv) {
                    Pv.Parsing -> Loading("正在读取文件…")
                    Pv.Converting -> Loading("正在生成排版预览…\n首次转换大文件需要几秒，请稍候")
                    Pv.Failed -> Box(Modifier.fillMaxSize(), contentAlignment = Alignment.Center) {
                        Column(horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(10.dp)) {
                            Text(
                                if (bytes == null) "读取失败，可能不是本账号保存的文件" else "这种格式暂不支持 App 内预览",
                                fontSize = 13.sp, color = Acc.Danger,
                            )
                            com.acc.tb.ui.admin.PrimaryButton("用其他应用打开") { onOpenOther() }
                        }
                    }
                    is Pv.Pdf -> PdfPagesList(pdfDoc, onOpenPage = { zoomPage = it })
                    is Pv.Web -> DocxWebPreview(
                        file = p.file,
                        modifier = Modifier.fillMaxSize(),
                        onFailed = { err ->
                            // 端内排版失败（加密、异常结构等）：退回纯文本，并把原因写在顶部
                            note = "端内排版不可用：$err"
                            webFailed = true
                        },
                    )
                    is Pv.Docx -> Column(Modifier.fillMaxSize()) {
                        if (note.isNotBlank()) {
                            Text(
                                "排版预览不可用：$note",
                                fontSize = 11.sp,
                                color = Acc.Muted,
                                modifier = Modifier
                                    .fillMaxWidth()
                                    .background(Acc.Brand.copy(alpha = 0.06f))
                                    .padding(horizontal = 12.dp, vertical = 6.dp),
                            )
                        }
                        DocxPreview(p.lines)
                    }
                    is Pv.Xlsx -> XlsxPreview(p.data, p.clipped)
                }
            }

            if (zoomPage >= 0 && pdfDoc != null) {
                PdfZoomDialog(pdfDoc, zoomPage, onClose = { zoomPage = -1 })
            }
        }
    }
}

@Composable
private fun Loading(text: String) {
    Box(Modifier.fillMaxSize(), contentAlignment = Alignment.Center) {
        Column(horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(12.dp)) {
            androidx.compose.material3.CircularProgressIndicator(
                modifier = Modifier.size(26.dp), strokeWidth = 2.dp, color = Acc.Brand,
            )
            Text(text, fontSize = 12.sp, color = Acc.Muted, lineHeight = 18.sp)
        }
    }
}

/** 把字节落到缓存目录，交给 PdfRenderer；同名同内容复用同一份文件 */
private fun pdfFileOf(ctx: android.content.Context, raw: ByteArray): File? {
    val sha = OfficeApi.sha256(raw)
    OfficeApi.localPdf(ctx, sha)?.let { return it }
    val f = OfficeApi.cacheFile(ctx, sha)
    return runCatching { f.writeBytes(raw); f }.getOrNull()
}

/** docx 原文落到缓存目录，交给端内 WebView 读取（按内容指纹命名，重复打开复用同一份） */
private fun docxSourceFile(ctx: android.content.Context, raw: ByteArray): File? {
    val sha = OfficeApi.sha256(raw)
    val dir = File(ctx.cacheDir, "docxweb").apply { if (!exists()) mkdirs() }
    val f = File(dir, "$sha.docx")
    if (f.exists() && f.length() == raw.size.toLong()) return f
    return runCatching {
        val tmp = File(dir, "$sha.tmp")
        tmp.writeBytes(raw)
        if (f.exists()) f.delete()
        tmp.renameTo(f)
        if (f.exists()) f else null
    }.getOrNull()
}

/** 纯文本兜底：只留前 PV_MAX_ROWS 段，避免几千段的公文把列表撑爆 */
private suspend fun parseDocxText(raw: ByteArray): List<String> = withContext(Dispatchers.Default) {
    val all = runCatching { OfficeReader.docxLines(raw, PV_MAX_ROWS) }.getOrElse { emptyList() }
    if (all.size > PV_MAX_ROWS) all.take(PV_MAX_ROWS) else all
}

@Composable
private fun DocxPreview(lines: List<String>) {
    LazyColumn(
        Modifier.fillMaxSize().padding(horizontal = 12.dp),
        contentPadding = androidx.compose.foundation.layout.PaddingValues(top = 6.dp, bottom = 28.dp),
        verticalArrangement = Arrangement.spacedBy(2.dp),
    ) {
        itemsIndexed(lines) { _, line ->
            if (line.isBlank()) {
                Spacer(Modifier.height(8.dp))
            } else {
                // 行内制表符撑成列间距，接近 Word 里表格行的观感
                Row {
                    line.split("\t").forEachIndexed { i, seg ->
                        if (i > 0) Spacer(Modifier.width(14.dp))
                        Text(seg, fontSize = 13.sp, color = Acc.Ink, lineHeight = 21.sp)
                    }
                }
            }
        }
    }
}

@Composable
private fun XlsxPreview(data: Pair<List<String>, Map<String, List<List<JVal>>>>, clipped: Int = 0) {
    val (order, sheets) = data
    var tab by remember { mutableIntStateOf(0) }
    val name = order.getOrNull(tab) ?: order.firstOrNull().orEmpty()
    val rows = sheets[name] ?: emptyList()
    val maxCols = remember(rows) { rows.maxOfOrNull { it.size } ?: 0 }

    Column(Modifier.fillMaxSize()) {
        if (order.size > 1) {
            LazyRow(
                horizontalArrangement = Arrangement.spacedBy(6.dp),
                contentPadding = androidx.compose.foundation.layout.PaddingValues(horizontal = 12.dp, vertical = 6.dp),
            ) {
                itemsIndexed(order) { i, n ->
                    Text(
                        n,
                        fontSize = 11.sp,
                        color = if (i == tab) Acc.Brand else Acc.Muted,
                        modifier = Modifier
                            .clip(RoundedCornerShape(9.dp))
                            .background(if (i == tab) Acc.Brand.copy(alpha = 0.12f) else Color.White.copy(alpha = 0.6f))
                            .clickable { tab = i }
                            .padding(horizontal = 9.dp, vertical = 5.dp),
                    )
                }
            }
        }
        Text(
            if (clipped > 0) "$name · 已预览前 ${rows.size} 行（另有 $clipped 行未展开）" else "$name · ${rows.size} 行",
            fontSize = 11.sp, color = Acc.Muted2,
            modifier = Modifier.padding(horizontal = 12.dp, vertical = 4.dp),
        )
        // 横向滚动放在整张表外层，行内不再各自挂一个可滚动节点：
        // 之前每行共用一个 ScrollState，滚一下要同时驱动上百个滚动节点，越大的表越卡。
        val hScroll = rememberScrollState()
        val totalW = (30 + 112 * maxCols.coerceAtLeast(1)).dp
        Row(Modifier.fillMaxSize().horizontalScroll(hScroll)) {
            LazyColumn(
                Modifier.width(totalW),
                contentPadding = androidx.compose.foundation.layout.PaddingValues(bottom = 28.dp),
            ) {
                itemsIndexed(rows) { idx, row ->
                    Row(
                        Modifier
                            .width(totalW)
                            .background(if (idx == 0) Color.White.copy(alpha = 0.72f) else Color.Transparent)
                            .padding(vertical = 5.dp, horizontal = 8.dp),
                    ) {
                        row.forEachIndexed { ci, v ->
                            val txt = OfficeReader.cellText(v)
                            if (ci == 0) {
                                Text(
                                    "${idx + 1}",
                                    fontSize = 10.sp,
                                    color = Acc.Muted2,
                                    fontFamily = FontFamily.Monospace,
                                    modifier = Modifier.width(30.dp),
                                )
                            }
                            Text(
                                txt,
                                fontSize = 11.sp,
                                color = Acc.Ink,
                                maxLines = 1,
                                modifier = Modifier.width(112.dp).padding(end = 6.dp),
                            )
                        }
                    }
                    Divider(color = Acc.Border.copy(alpha = 0.6f))
                }
            }
        }
    }
}


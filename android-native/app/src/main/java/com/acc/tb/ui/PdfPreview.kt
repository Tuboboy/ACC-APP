package com.acc.tb.ui

import android.graphics.Bitmap
import android.graphics.pdf.PdfRenderer
import android.os.ParcelFileDescriptor
import androidx.activity.compose.BackHandler
import androidx.compose.ui.window.Dialog
import androidx.compose.ui.window.DialogProperties
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.gestures.detectTapGestures
import androidx.compose.foundation.gestures.detectTransformGestures
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.aspectRatio
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.produceState
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import java.io.File
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import kotlinx.coroutines.withContext

/**
 * App 内 PDF 预览（排版预览的最终形态）。
 *
 * 为什么是 PDF：安卓没有 iOS QuickLook 那种系统 Office 渲染器，端内自己排 docx 永远做不到表格、
 * 字号、缩进、签章位置都对。站点用 soffice 把 docx 转成 PDF 后，这里用系统 [PdfRenderer] 按页出图，
 * 观感就是 Word 打印出来的样子，而且渲染一页只要几十毫秒。
 *
 * 实现要点：
 * - [PdfRenderer] 不是线程安全的，一个文件开一个实例 + Mutex 串行渲染；离开页面时 close；
 * - 每页按「屏幕宽（上限 1240px）」渲染，LazyColumn 只渲染看得见的页，不做全量预渲染；
 * - 小页缓存 6 张，放大页（[PdfZoomPage]）按 2 倍宽单独渲染后覆盖缓存。
 */
class PdfDoc(path: String) {
    private val pfd = ParcelFileDescriptor.open(File(path), ParcelFileDescriptor.MODE_READ_ONLY)
    private val renderer = PdfRenderer(pfd)
    private val lock = Mutex()
    private val cache = LinkedHashMap<Int, Pair<Int, Bitmap>>()

    val count: Int get() = runCatching { renderer.pageCount }.getOrDefault(0)
    val widthRatio: Float
        get() = runCatching {
            renderer.openPage(0).use { it.height.toFloat() / it.width.toFloat() }
        }.getOrDefault(1.414f)

    suspend fun bitmap(index: Int, width: Int): Bitmap? = withContext(Dispatchers.IO) {
        if (index < 0 || index >= count) return@withContext null
        lock.withLock {
            cache[index]?.let { (w, b) -> if (w >= width && !b.isRecycled) return@withLock b }
            runCatching {
                renderer.openPage(index).use { page ->
                    val h = (width.toFloat() * page.height / page.width).toInt().coerceAtLeast(1)
                    val bmp = Bitmap.createBitmap(width, h, Bitmap.Config.ARGB_8888)
                    bmp.eraseColor(android.graphics.Color.WHITE)
                    page.render(bmp, null, null, PdfRenderer.Page.RENDER_MODE_FOR_DISPLAY)
                    if (cache.size > 4) cache.remove(cache.keys.first())
                    cache[index] = width to bmp
                    bmp
                }
            }.getOrNull()
        }
    }

    fun close() {
        runCatching { renderer.close() }
        runCatching { pfd.close() }
    }
}

/** 按页纵向排列的 PDF 预览；点某一页进放大页。doc 的生命周期由调用方管理 */
@Composable
fun PdfPagesList(
    doc: PdfDoc?,
    modifier: Modifier = Modifier,
    onOpenPage: (Int) -> Unit,
) {
    if (doc == null || doc.count <= 0) {
        Box(modifier.fillMaxSize(), contentAlignment = Alignment.Center) {
            Text("PDF 打不开或已损坏", fontSize = 13.sp, color = Acc.Danger)
        }
        return
    }

    val conf = LocalConfiguration.current
    val density = LocalDensity.current
    val screenW = with(density) { conf.screenWidthDp.dp.toPx().toInt() }
    val renderW = screenW.coerceAtMost(1080)

    LazyColumn(
        modifier.fillMaxSize(),
        contentPadding = PaddingValues(top = 8.dp, bottom = 28.dp),
        verticalArrangement = Arrangement.spacedBy(10.dp),
    ) {
        items(doc.count) { i ->
            PdfPageCard(doc, i, renderW, doc.count, doc.widthRatio, onOpenPage)
        }
    }
}

@Composable
private fun PdfPageCard(
    doc: PdfDoc,
    index: Int,
    widthPx: Int,
    total: Int,
    ratio: Float,
    onOpen: (Int) -> Unit,
) {
    val bmp by produceState<Bitmap?>(null, index, widthPx) {
        value = doc.bitmap(index, widthPx)
    }
    Box(Modifier.fillMaxWidth().padding(horizontal = 12.dp)) {
        Box(
            Modifier
                .fillMaxWidth()
                .clip(RoundedCornerShape(10.dp))
                .background(Color.White)
                .clickable { onOpen(index) },
        ) {
            val b = bmp
            if (b == null) {
                Box(
                    Modifier.fillMaxWidth().aspectRatio(1f / ratio.coerceIn(0.5f, 2f)),
                    contentAlignment = Alignment.Center,
                ) {
                    CircularProgressIndicator(Modifier.size(20.dp), strokeWidth = 2.dp, color = Acc.Brand.copy(alpha = 0.7f))
                }
            } else {
                Image(
                    b.asImageBitmap(),
                    contentDescription = "第 ${index + 1} 页",
                    modifier = Modifier.fillMaxWidth(),
                    contentScale = ContentScale.FillWidth,
                )
            }
        }
        Text(
            "${index + 1} / $total",
            fontSize = 10.sp,
            color = Acc.Muted2,
            modifier = Modifier
                .align(Alignment.BottomEnd)
                .padding(8.dp)
                .clip(RoundedCornerShape(50))
                .background(Acc.CardBg.copy(alpha = 0.86f))
                .padding(horizontal = 7.dp, vertical = 2.dp),
        )
    }
}

/**
 * 单页放大：独立全屏弹窗（不是页面里的一层 Box）。
 *
 * 为什么要用 Dialog：放大页原来是塞在文件页内容区的 Box，底部的「关闭」正好压在底部 Tab 栏上方，
 * 触摸事件被 Tab 栏那一层吃掉——看得见却点不动。改成 Dialog 后它自己一个窗口、盖住 Tab 栏，
 * 整页都能接手势，也顺便获得真正的全屏阅读。
 */
@Composable
fun PdfZoomDialog(doc: PdfDoc, index: Int, onClose: () -> Unit) {
    Dialog(
        onDismissRequest = onClose,
        properties = DialogProperties(usePlatformDefaultWidth = false, dismissOnBackPress = true),
    ) {
        DialogChrome()
        PdfZoomPage(doc, index, onClose)
    }
}

@Composable
private fun PdfZoomPage(doc: PdfDoc, index: Int, onClose: () -> Unit) {
    BackHandler { onClose() }
    var scale by remember { mutableFloatStateOf(1f) }
    var offset by remember { mutableStateOf(Offset.Zero) }

    val conf = LocalConfiguration.current
    val density = LocalDensity.current
    val screenW = with(density) { conf.screenWidthDp.dp.toPx().toInt() }
    // 放大页按 2 倍宽渲染，放大到 2 倍仍然清晰
    val hiW = (screenW * 1.8f).toInt().coerceAtMost(2000)
    val bmp by produceState<Bitmap?>(null, index) { value = doc.bitmap(index, hiW) }

    Box(
        Modifier
            .fillMaxSize()
            .background(androidx.compose.ui.graphics.Color(0xFF0D1015))
            .pointerInput(Unit) {
                detectTransformGestures { _, pan, zoom, _ ->
                    scale = (scale * zoom).coerceIn(1f, 5f)
                    offset = if (scale <= 1.02f) Offset.Zero else offset + pan
                }
            }
            .pointerInput(Unit) {
                detectTapGestures(
                    onDoubleTap = {
                        if (scale > 1.5f) {
                            scale = 1f
                            offset = Offset.Zero
                        } else {
                            scale = 2.5f
                        }
                    },
                    onTap = { },
                )
            },
    ) {
        bmp?.let {
            Image(
                it.asImageBitmap(),
                contentDescription = "第 ${index + 1} 页",
                modifier = Modifier
                    .fillMaxSize()
                    .graphicsLayer {
                        scaleX = scale
                        scaleY = scale
                        translationX = offset.x
                        translationY = offset.y
                    },
                contentScale = ContentScale.Fit,
            )
        } ?: Box(Modifier.fillMaxSize(), contentAlignment = Alignment.Center) {
            CircularProgressIndicator(Modifier.size(24.dp), strokeWidth = 2.dp, color = Color.White.copy(alpha = 0.8f))
        }

        // 页码：右上角常驻小胶囊（给用户知道现在第几页）
        Column(
            Modifier
                .align(Alignment.TopEnd)
                .statusBarsPadding()
                .padding(top = 12.dp, end = 12.dp)
                .clip(RoundedCornerShape(50))
                .background(Color(0xCC1A1F27))
                .padding(horizontal = 11.dp, vertical = 5.dp),
        ) {
            Text("${index + 1} / ${doc.count}", fontSize = 12.sp, color = Color.White.copy(alpha = 0.9f))
        }

        // 关闭：底部居中大胶囊，拇指够得到；也支持返回键
        Column(
            Modifier
                .align(Alignment.BottomCenter)
                .navigationBarsPadding()
                .padding(bottom = 24.dp)
                .clip(RoundedCornerShape(50))
                .background(Color(0xE61A1F27))
                .clickable { onClose() }
                .padding(horizontal = 26.dp, vertical = 10.dp),
        ) {
            Text("关闭", fontSize = 14.sp, color = Color.White)
        }
    }
}

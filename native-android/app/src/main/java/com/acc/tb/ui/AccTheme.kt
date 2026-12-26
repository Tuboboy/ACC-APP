package com.acc.tb.ui

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxScope
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.LocalRippleConfiguration
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.RippleConfiguration
import androidx.compose.material3.Typography
import androidx.compose.material3.darkColorScheme
import androidx.compose.material3.lightColorScheme
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.remember
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.FilterQuality
import androidx.compose.ui.graphics.ImageBitmap
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.IntOffset
import androidx.compose.ui.unit.IntSize
import androidx.compose.ui.unit.dp

/**
 * 对齐 iOS 端 ACCTheme.swift 的配色（网页版「液态玻璃」设计语言）。
 * 中性色与卡片色都按 [com.acc.tb.data.AppTheme.dark] 动态取，支持浅色 / 深色两套。
 */
object Acc {
    private val d: Boolean get() = com.acc.tb.data.AppTheme.dark

    val Brand = Color(0xFF2F6FED)
    val BrandDeep = Color(0xFF1A4D8F)
    val BrandLight = Color(0xFF5B93E6)

    val Ok: Color get() = if (d) Color(0xFF3ECF8E) else Color(0xFF0F8A56)
    val Warn: Color get() = if (d) Color(0xFFE2B44E) else Color(0xFF9A6A10)
    val Danger: Color get() = if (d) Color(0xFFFF6F6A) else Color(0xFFC7403C)

    val Ink: Color get() = if (d) Color(0xFFE7EDF6) else Color(0xFF1B2433)
    val Muted: Color get() = if (d) Color(0xFFA9B4C4) else Color(0xFF6B7480)
    val Muted2: Color get() = if (d) Color(0xFF7F8A9C) else Color(0xFF9AA3B0)
    val Border: Color get() = if (d) Color(0xFF2B3647) else Color(0xFFE2E8F2)
    val Surface: Color get() = if (d) Color(0xFF161E2B) else Color(0xFFFFFFFF)

    /** 玻璃卡底色 / 描边 */
    val CardBg: Color get() = if (d) Color(0xF2161E2B) else Color.White.copy(alpha = 0.74f)
    val CardEdge: Color get() = if (d) Color.White.copy(alpha = 0.07f) else Color.White.copy(alpha = 0.85f)

    /** 弹层 / 输入框底色 */
    val SheetBg: Color get() = if (d) Color(0xFF141B26) else Color(0xFFF7F9FD)
    val FieldBg: Color get() = if (d) Color(0xFF1C2533) else Color(0xFFF4F7FC)

    /** 页面底色：上浅下深的冷调渐变 + 右上暖光，与 iOS 的 ACCBackground 一致 */
    val pageStops: List<Color>
        get() = if (d) listOf(Color(0xFF0C121B), Color(0xFF101826), Color(0xFF0A1017))
        else listOf(Color(0xFFF8FAFD), Color(0xFFEEF3FB), Color(0xFFE8F0FA))

    val brandGradient = Brush.linearGradient(listOf(BrandLight, Brand, BrandDeep))
    val buttonGradient = Brush.linearGradient(
        listOf(Color(0xFF69A2F0), Brand, BrandDeep),
    )
}

private val AccLight = lightColorScheme(
    primary = Acc.Brand,
    onPrimary = Color.White,
    secondary = Acc.BrandLight,
    background = Color(0xFFF4F7FC),
    onBackground = Color(0xFF1B2433),
    surface = Color.White,
    onSurface = Color(0xFF1B2433),
    error = Color(0xFFC7403C),
)

private val AccDark = darkColorScheme(
    primary = Color(0xFF6FA0FF),
    onPrimary = Color.White,
    secondary = Color(0xFF5B93E6),
    background = Color(0xFF0C121B),
    onBackground = Color(0xFFE7EDF6),
    surface = Color(0xFF161E2B),
    onSurface = Color(0xFFE7EDF6),
    error = Color(0xFFFF6F6A),
)

private val AccType = Typography()

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun AccTheme(content: @Composable () -> Unit) {
    // 全局水波纹改成品牌淡蓝（默认是 onSurface 灰），并按形状裁剪到圆角内 —— 
    // 原来灰色蒙版在圆角卡上会露出一块方块角。
    CompositionLocalProvider(
        LocalRippleConfiguration provides RippleConfiguration(color = Acc.Brand.copy(alpha = 0.12f)),
    ) {
        MaterialTheme(colorScheme = if (com.acc.tb.data.AppTheme.dark) AccDark else AccLight, typography = AccType) {
            content()
        }
    }
}

/**
 * 整屏渐变底（对应 iOS 的 ACCBackground）：竖向渐变 + 右上暖色光晕 + 左下青色光晕。
 *
 * 性能：这层底在每个页面最底下，滚动时整窗每帧都要重放绘制指令 —— 以前是
 * 1 个整屏线性渐变 + 3 个大半径径向渐变（半径接近屏宽），等于每帧按百万像素级别铺 4 层渐变，
 * 高刷机上就是「明明 120Hz 却感觉掉帧」。现在整块底一次性画进 1/2 分辨率的位图缓存，
 * 尺寸或深浅色变了才重画，滚动时只是一次贴图。
 */
private class PageBgCache {
    var image: ImageBitmap? = null
    var w = 0
    var h = 0
    var dark = false
}

private fun renderPageBg(pxW: Int, pxH: Int, dark: Boolean): ImageBitmap {
    val w = (pxW / 2).coerceAtLeast(4)
    val h = (pxH / 2).coerceAtLeast(4)
    val bmp = android.graphics.Bitmap.createBitmap(w, h, android.graphics.Bitmap.Config.ARGB_8888)
    val canvas = android.graphics.Canvas(bmp)
    val paint = android.graphics.Paint(android.graphics.Paint.FILTER_BITMAP_FLAG)

    val stops = if (dark) intArrayOf(0xFF0C121B.toInt(), 0xFF101826.toInt(), 0xFF0A1017.toInt())
    else intArrayOf(0xFFF8FAFD.toInt(), 0xFFEEF3FB.toInt(), 0xFFE8F0FA.toInt())
    paint.shader = android.graphics.LinearGradient(
        0f, 0f, 0f, h.toFloat(), stops, floatArrayOf(0f, 0.55f, 1f),
        android.graphics.Shader.TileMode.CLAMP,
    )
    canvas.drawRect(0f, 0f, w.toFloat(), h.toFloat(), paint)

    fun glow(rgb: Int, alpha: Float, cx: Float, cy: Float, r: Float) {
        val p = android.graphics.Paint(android.graphics.Paint.FILTER_BITMAP_FLAG)
        val a = (alpha.coerceIn(0f, 1f) * 255).toInt()
        val argb = (a shl 24) or (rgb and 0x00FFFFFF)
        p.shader = android.graphics.RadialGradient(
            cx, cy, r, argb, android.graphics.Color.TRANSPARENT,
            android.graphics.Shader.TileMode.CLAMP,
        )
        canvas.drawCircle(cx, cy, r, p)
    }
    val warm = if (dark) 0x3A2A1C else 0xFFE8D2
    val mint = if (dark) 0x123028 else 0xD6F1E4
    val cool = if (dark) 0x16233B else 0xD8E4FF
    glow(warm, if (dark) 0.35f else 0.55f, w * 0.94f, h * 0.02f, w * 0.75f)
    glow(mint, if (dark) 0.30f else 0.50f, w * 0.08f, h * 0.92f, w * 0.70f)
    glow(cool, if (dark) 0.45f else 0.45f, w * 0.86f, h * 0.55f, w * 0.60f)
    return bmp.asImageBitmap()
}

@Composable
fun AccBackground(
    modifier: Modifier = Modifier,
    content: @Composable BoxScope.() -> Unit,
) {
    val dark = com.acc.tb.data.AppTheme.dark
    val cache = remember { PageBgCache() }
    Box(modifier.fillMaxSize()) {
        // 底色先铺一层纯色，位图还没画好（第一帧）时也不会闪白
        Box(Modifier.fillMaxSize().background(if (dark) Color(0xFF0C121B) else Color(0xFFF4F7FC)))
        Canvas(Modifier.fillMaxSize()) {
            val pxW = size.width.toInt().coerceAtLeast(1)
            val pxH = size.height.toInt().coerceAtLeast(1)
            // 只按宽度和深浅色做键：键盘弹起会把高度压小，跟着重画整张位图会卡一下，
            // 竖向渐变本身拉伸后看不出差别
            if (cache.image == null || cache.w != pxW || cache.dark != dark) {
                cache.image = renderPageBg(pxW, pxH, dark)
                cache.w = pxW
                cache.h = pxH
                cache.dark = dark
            }
            cache.image?.let { img ->
                drawImage(
                    img,
                    srcOffset = IntOffset.Zero,
                    srcSize = IntSize(img.width, img.height),
                    dstOffset = IntOffset.Zero,
                    dstSize = IntSize(pxW, pxH),
                    filterQuality = FilterQuality.Low,
                )
            }
        }
        content()
    }
}

/** 白色玻璃卡（对应 iOS 的卡片填充 + 白描边 + 投影） */
@Composable
fun GlassCard(
    modifier: Modifier = Modifier,
    corner: Dp = 18.dp,
    content: @Composable BoxScope.() -> Unit,
) {
    val shape = RoundedCornerShape(corner)
    Box(
        modifier
            // 先裁形状再上底：卡片内的行点击水波纹会被裁到圆角里，
            // 不会在四个角露出方形的一小块灰
            .clip(shape)
            .background(Acc.CardBg, shape)
            .border(1.dp, Acc.CardEdge, shape),
        content = content,
    )
}

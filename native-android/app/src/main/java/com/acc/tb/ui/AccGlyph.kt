package com.acc.tb.ui

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.ui.Alignment
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.StrokeJoin
import androidx.compose.ui.graphics.drawscope.DrawScope
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp

/**
 * 行内小图标：iOS 那套 SF Symbols 的名（key / person / globe / bubble …）在
 * `material-icons-core` 里大多没有，这里统一用 Canvas 按 24×24 网格自绘，
 * 保证设置页、全局设置页的每一行都和 iOS 对得上。
 */
@Composable
fun AccGlyph(kind: String, tint: Color, size: Dp = 20.dp, weight: Float = 1.7f) {
    Canvas(Modifier.size(size)) {
        drawGlyph(kind, tint, weight)
    }
}

private fun DrawScope.drawGlyph(kind: String, tint: Color, weight: Float) {
    val u = size.minDimension / 24f
    fun o(x: Float, y: Float) = Offset(x * u, y * u)
    val st = Stroke(width = weight * u, cap = StrokeCap.Round, join = StrokeJoin.Round)

    fun line(x1: Float, y1: Float, x2: Float, y2: Float) =
        drawLine(tint, o(x1, y1), o(x2, y2), strokeWidth = weight * u, cap = StrokeCap.Round)

    fun arc(x: Float, y: Float, r: Float, from: Float, sweep: Float) =
        drawArc(tint, from, sweep, false, o(x - r, y - r), Size(2 * r * u, 2 * r * u), style = st)

    fun ring(x: Float, y: Float, r: Float) =
        drawCircle(tint, r * u, o(x, y), style = st)

    fun dot(x: Float, y: Float, r: Float) = drawCircle(tint, r * u, o(x, y))

    fun rect(x1: Float, y1: Float, x2: Float, y2: Float, r: Float = 2f) {
        drawRoundRect(
            tint, o(x1, y1), Size((x2 - x1) * u, (y2 - y1) * u),
            cornerRadius = androidx.compose.ui.geometry.CornerRadius(r * u, r * u), style = st,
        )
    }

    fun path(block: Path.() -> Unit) {
        val p = Path().apply { block() }
        // 把 0..24 的坐标换成实际像素
        val m = androidx.compose.ui.graphics.Matrix()
        m.scale(u, u)
        p.transform(m)
        drawPath(p, tint, style = st)
    }

    when (kind) {
        "key" -> {
            ring(8.2f, 8.2f, 3.6f)
            line(10.8f, 10.8f, 19.5f, 19.5f)
            line(15.8f, 15.8f, 18.2f, 13.4f)
            line(17.6f, 17.6f, 20f, 15.2f)
        }
        "person" -> {
            ring(12f, 8f, 3.3f)
            arc(12f, 19.5f, 7.2f, 200f, 140f)
        }
        "users" -> {
            ring(9.5f, 9f, 2.9f)
            arc(9.5f, 19f, 6f, 200f, 140f)
            arc(17f, 10f, 2.4f, 280f, 160f)
            path {
                moveTo(15.6f, 19f)
                cubicTo(16.6f, 18.9f, 18.6f, 18.2f, 19.4f, 16.6f)
            }
        }
        "palette" -> {
            rect(4f, 4f, 20f, 20f, 5f)
            dot(9f, 9f, 1.5f)
            dot(15f, 9f, 1.5f)
            dot(9f, 15f, 1.5f)
        }
        "sliders" -> {
            line(4f, 7f, 20f, 7f); dot(9f, 7f, 2f)
            line(4f, 12f, 20f, 12f); dot(15f, 12f, 2f)
            line(4f, 17f, 20f, 17f); dot(8f, 17f, 2f)
        }
        "globe" -> {
            ring(12f, 12f, 8f)
            drawOval(tint, o(8f, 4f), Size(8 * u, 16 * u), style = st)
            line(4.2f, 12f, 19.8f, 12f)
            line(5.4f, 8f, 18.6f, 8f)
            line(5.4f, 16f, 18.6f, 16f)
        }
        "safari" -> {
            ring(12f, 12f, 8f)
            path {
                moveTo(15.6f, 8.4f); lineTo(13.4f, 13.4f); lineTo(8.4f, 15.6f); lineTo(10.6f, 10.6f); close()
            }
        }
        "trash" -> {
            line(4.5f, 7f, 19.5f, 7f)
            path { moveTo(9.5f, 7f); lineTo(9.5f, 5.2f); lineTo(14.5f, 5.2f); lineTo(14.5f, 7f) }
            path { moveTo(6.6f, 7f); lineTo(7.6f, 19.4f); lineTo(16.4f, 19.4f); lineTo(17.4f, 7f) }
            line(10.4f, 10.5f, 10.8f, 16.2f)
            line(13.6f, 10.5f, 13.2f, 16.2f)
        }
        "antenna" -> {
            dot(12f, 18.6f, 1.6f)
            arc(12f, 18.6f, 4.2f, 200f, 140f)
            arc(12f, 18.6f, 7.6f, 205f, 130f)
            line(12f, 17f, 12f, 13.4f)
        }
        "history" -> {
            ring(12f, 12f, 8f)
            line(12f, 7.6f, 12f, 12.4f)
            line(12f, 12.4f, 15.6f, 14f)
        }
        "clipboard" -> {
            rect(5.6f, 4.8f, 18.4f, 20f, 3f)
            rect(9.4f, 3.2f, 14.6f, 6.4f, 1.6f)
            line(9f, 10f, 15f, 10f)
            line(9f, 13.6f, 15f, 13.6f)
            line(9f, 17.2f, 12.6f, 17.2f)
        }
        "bubble" -> {
            path {
                moveTo(5.4f, 5.2f); lineTo(18.6f, 5.2f)
                cubicTo(19.6f, 5.2f, 20.2f, 5.8f, 20.2f, 6.8f)
                lineTo(20.2f, 14.2f)
                cubicTo(20.2f, 15.2f, 19.6f, 15.8f, 18.6f, 15.8f)
                lineTo(11.4f, 15.8f); lineTo(8.2f, 19.4f); lineTo(8.2f, 15.8f)
                lineTo(5.4f, 15.8f)
                cubicTo(4.4f, 15.8f, 3.8f, 15.2f, 3.8f, 14.2f)
                lineTo(3.8f, 6.8f)
                cubicTo(3.8f, 5.8f, 4.4f, 5.2f, 5.4f, 5.2f)
                close()
            }
        }
        "refresh" -> {
            arc(12f, 12f, 7.6f, 300f, 300f)
            path { moveTo(12f, 3.4f); lineTo(15f, 6.2f); lineTo(11.4f, 8.2f) }
        }
        "contact" -> {
            ring(10.5f, 8.6f, 3.1f)
            arc(10.5f, 19f, 6.4f, 200f, 140f)
            ring(18.4f, 17.6f, 3.2f)
            line(18.4f, 16.2f, 18.4f, 18.2f)
            dot(18.4f, 19.6f, 0.85f)
        }
        "info" -> {
            ring(12f, 12f, 8.2f)
            dot(12f, 8.2f, 1.05f)
            line(12f, 11.2f, 12f, 16.6f)
        }
        "doc" -> {
            path {
                moveTo(6f, 3.6f); lineTo(14f, 3.6f); lineTo(18.6f, 8.2f); lineTo(18.6f, 20.4f); lineTo(6f, 20.4f); close()
            }
            path { moveTo(14f, 3.6f); lineTo(14f, 8.2f); lineTo(18.6f, 8.2f) }
            line(8.8f, 12.4f, 15.4f, 12.4f)
            line(8.8f, 16f, 15.4f, 16f)
        }
        "folder" -> {
            path {
                moveTo(4f, 7.2f)
                cubicTo(4f, 6.3f, 4.7f, 5.6f, 5.6f, 5.6f)
                lineTo(9.4f, 5.6f); lineTo(11.2f, 7.8f); lineTo(18.4f, 7.8f)
                cubicTo(19.3f, 7.8f, 20f, 8.5f, 20f, 9.4f)
                lineTo(20f, 17.2f)
                cubicTo(20f, 18.1f, 19.3f, 18.8f, 18.4f, 18.8f)
                lineTo(5.6f, 18.8f)
                cubicTo(4.7f, 18.8f, 4f, 18.1f, 4f, 17.2f)
                close()
            }
        }
        "megaphone" -> {
            path {
                moveTo(4.4f, 10f); lineTo(13f, 5.6f); lineTo(13f, 18.4f); lineTo(4.4f, 14f); close()
            }
            line(15.4f, 9.2f, 15.4f, 14.8f)
            arc(16.6f, 12f, 2.6f, -62f, 124f)
        }
        "shield" -> {
            path {
                moveTo(12f, 3.6f)
                lineTo(19.2f, 6.4f); lineTo(19.2f, 12.4f)
                cubicTo(19.2f, 16.6f, 16f, 19.4f, 12f, 20.6f)
                cubicTo(8f, 19.4f, 4.8f, 16.6f, 4.8f, 12.4f)
                lineTo(4.8f, 6.4f); close()
            }
            path { moveTo(9f, 11.6f); lineTo(11.4f, 14f); lineTo(15.4f, 9.2f) }
        }
        "star" -> {
            path {
                moveTo(12f, 3.8f); lineTo(14.5f, 9.2f); lineTo(20.2f, 9.8f)
                lineTo(15.9f, 13.8f); lineTo(17.2f, 19.6f); lineTo(12f, 16.6f)
                lineTo(6.8f, 19.6f); lineTo(8.1f, 13.8f); lineTo(3.8f, 9.8f); lineTo(9.5f, 9.2f); close()
            }
        }
        "lock" -> {
            rect(5.2f, 10.6f, 18.8f, 20.4f, 3f)
            arc(12f, 10.2f, 4.6f, 180f, 180f)
        }
        "search" -> {
            ring(10.6f, 10.6f, 6.2f)
            line(15.4f, 15.4f, 20f, 20f)
        }
        "back" -> {
            path { moveTo(14.6f, 5.4f); lineTo(8f, 12f); lineTo(14.6f, 18.6f) }
        }
        "chevron" -> {
            path { moveTo(9.4f, 5.4f); lineTo(16f, 12f); lineTo(9.4f, 18.6f) }
        }
        "check" -> {
            line(5.2f, 12.6f, 9.8f, 17.2f)
            line(9.8f, 17.2f, 18.8f, 7.2f)
        }
        "plus" -> {
            line(12f, 5f, 12f, 19f)
            line(5f, 12f, 19f, 12f)
        }
        "exit" -> {
            rect(4f, 4.4f, 13.6f, 19.6f, 2.6f)
            line(16.4f, 12f, 21f, 12f)
            path { moveTo(18.4f, 9.6f); lineTo(21f, 12f); lineTo(18.4f, 14.4f) }
        }
        else -> ring(12f, 12f, 8f)
    }
}

/** 给 DrawScope 之外的调用（比如 Canvas 内部再画一层）用 */
internal fun DrawScope.glyphAt(kind: String, tint: Color, weight: Float = 1.7f) = drawGlyph(kind, tint, weight)

/** 图标方块：圆角方块 + 中间那枚线性图标，对应 iOS 行首的符号列 */
@Composable
fun GlyphTile(kind: String, size: Dp = 30.dp, tint: Color = Acc.Brand, plate: Color = Acc.Brand.copy(alpha = 0.12f)) {
    Box(
        Modifier.size(size).background(plate, RoundedCornerShape(size * 0.3f)),
        contentAlignment = Alignment.Center,
    ) {
        AccGlyph(kind, tint, size * 0.6f)
    }
}

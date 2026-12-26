package com.acc.tb.ui

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.layout.size
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size

/**
 * 底部 Tab 的自绘图标，形状对齐 iOS SF Symbols：
 * stack（square.stack.3d.up）/ docsearch（doc.text.magnifyingglass）/ folder / gear。
 */
enum class TabIcon { Stack, DocSearch, Folder, Gear }

@Composable
fun TabGlyph(kind: TabIcon, tint: Color, size: Dp = 22.dp, selected: Boolean = false) {
    Canvas(Modifier.size(size)) {
        val s = this.size.minDimension
        val w = s * if (selected) 0.085f else 0.075f
        val stroke = Stroke(width = w)
        fun rr(x: Float, y: Float, r: Float, cw: Float, ch: Float) {
            drawRoundRect(
                color = tint,
                topLeft = Offset(x * s, y * s),
                size = Size(cw * s, ch * s),
                cornerRadius = CornerRadius(r * s, r * s),
                style = stroke,
            )
        }
        when (kind) {
            TabIcon.Stack -> {
                // 三张错位叠起来的卡片：后两张只露顶部
                rr(0.10f, 0.14f, 0.16f, 0.66f, 0.20f)
                rr(0.18f, 0.32f, 0.16f, 0.66f, 0.20f)
                drawRoundRect(
                    color = tint,
                    topLeft = Offset(0.26f * s, 0.50f * s),
                    size = Size(0.66f * s, 0.36f * s),
                    cornerRadius = CornerRadius(0.16f * s, 0.16f * s),
                    style = Stroke(width = w * 1.15f),
                )
            }
            TabIcon.DocSearch -> {
                rr(0.10f, 0.08f, 0.14f, 0.56f, 0.68f)
                // 文档里的三条文字线
                for (i in 0..2) {
                    val y = (0.22f + i * 0.14f) * s
                    drawLine(tint, Offset(0.21f * s, y), Offset(if (i == 2) 0.36f * s else 0.55f * s, y), strokeWidth = w * 0.85f)
                }
                // 放大镜
                drawCircle(tint, radius = 0.16f * s, center = Offset(0.66f * s, 0.62f * s), style = Stroke(width = w * 1.15f))
                drawLine(tint, Offset(0.77f * s, 0.74f * s), Offset(0.90f * s, 0.88f * s), strokeWidth = w * 1.3f)
            }
            TabIcon.Folder -> {
                val p = Path().apply {
                    moveTo(0.08f * s, 0.28f * s)
                    lineTo(0.40f * s, 0.28f * s)
                    lineTo(0.48f * s, 0.38f * s)
                    lineTo(0.92f * s, 0.38f * s)
                    lineTo(0.92f * s, 0.80f * s)
                    lineTo(0.08f * s, 0.80f * s)
                    close()
                }
                drawPath(p, tint, style = Stroke(width = w, join = androidx.compose.ui.graphics.StrokeJoin.Round))
            }
            TabIcon.Gear -> {
                val cx = 0.5f * s; val cy = 0.5f * s
                val rOut = 0.40f * s
                val teeth = 8
                val p = Path()
                for (i in 0 until teeth * 2) {
                    val a = (Math.PI / teeth) * i - Math.PI / 2
                    val r = if (i % 2 == 0) rOut else rOut * 0.76f
                    val x = cx + (Math.cos(a) * r).toFloat()
                    val y = cy + (Math.sin(a) * r).toFloat()
                    if (i == 0) p.moveTo(x, y) else p.lineTo(x, y)
                }
                p.close()
                drawPath(p, tint, style = Stroke(width = w * 0.85f, join = androidx.compose.ui.graphics.StrokeJoin.Round))
                drawCircle(tint, radius = 0.14f * s, center = Offset(cx, cy), style = Stroke(width = w * 0.85f))
            }
        }
    }
}

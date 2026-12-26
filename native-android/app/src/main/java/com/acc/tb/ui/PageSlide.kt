package com.acc.tb.ui

import androidx.compose.animation.AnimatedContent
import androidx.compose.animation.core.CubicBezierEasing
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.tween
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.togetherWith
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxScope
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.consumeWindowInsets
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.statusBars
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.runtime.snapshotFlow
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.unit.dp
import kotlinx.coroutines.flow.first



/**
 * 二级页推入 / 返回的统一动效（全 App 共用，替代各页各写一套的 AnimatedContent）。
 *
 * 手感：根页整体左移一点、被压暗，二级页整页从右侧滑入；返回反向，退场走完才卸载。
 *
 * 性能是这里的第一约束（上一版进度在组合里被读，每帧都把整页重组一遍，滑动时会卡）：
 * 1. 进度只在 graphicsLayer 的绘制 lambda 里读，绝不在组合作用域读——
 *    否则每一帧都会重组 PageSlide 和它的两个孩子（根页整个列表要重新组合一遍）；
 * 2. 压暗层常驻组合，只用 alpha 控制，不做 `if (p > 0f)` 这种逐帧变化的组合分支；
 * 3. 根页只做平移，不加 alpha / 缩放，避免整页离屏合成。
 */
private val slideEaseOut = CubicBezierEasing(0.32f, 0.72f, 0f, 1f)

@Composable
fun PageSlide(
    open: Boolean,
    modifier: Modifier = Modifier,
    dim: Float = 0.16f,
    root: @Composable BoxScope.() -> Unit,
    page: @Composable BoxScope.() -> Unit,
) {
    val p by animateFloatAsState(
        targetValue = if (open) 1f else 0f,
        animationSpec = tween(durationMillis = if (open) 300 else 260, easing = slideEaseOut),
        label = "page-slide",
    )

    // 退场动画走完再卸载二级页，避免滑到一半整页消失
    var mounted by remember { mutableStateOf(open) }
    LaunchedEffect(open) {
        if (open) {
            mounted = true
        } else if (mounted) {
            snapshotFlow { p }.first { it <= 0.001f }
            mounted = false
        }
    }

    Box(modifier.fillMaxSize()) {
        // 根页：只平移，进度在绘制阶段读
        Box(
            Modifier
                .fillMaxSize()
                .graphicsLayer { translationX = -size.width * 0.16f * p },
            content = root,
        )
        // 压暗层：常驻，用 drawBehind 直接画一层半透明黑，
        // 不走 graphicsLayer 的 alpha（那会给整屏开一张离屏缓冲，低端机上白花一笔）
        Box(
            Modifier
                .fillMaxSize()
                .drawBehind { drawRect(Color.Black, alpha = dim * p) },
        )
        if (mounted) {
            AccBackground(
                Modifier.fillMaxSize().graphicsLayer { translationX = size.width * (1f - p) },
            ) { page() }
        }
    }
}

/**
 * 同一个二级页里再往下钻（例如「关于 → 开源许可」）时的轻量换页：
 * 只做淡入淡出，不再整页横滑 + 缩放，层级深了也不来回晃。
 */
@Composable
fun SwapFade(key: Any, content: @Composable (Any) -> Unit) {
    AnimatedContent(
        targetState = key,
        transitionSpec = { fadeIn(tween(150)) togetherWith fadeOut(tween(100)) },
        label = "swap-fade",
    ) { k -> content(k) }
}

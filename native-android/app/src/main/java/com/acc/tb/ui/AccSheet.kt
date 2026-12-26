package com.acc.tb.ui

import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.CubicBezierEasing
import androidx.compose.animation.core.animate
import androidx.compose.animation.core.tween
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.gestures.Orientation
import androidx.compose.foundation.gestures.DraggableState
import androidx.compose.foundation.gestures.draggable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxScope
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.consumeWindowInsets
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.imePadding
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.statusBars
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.SideEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.compositionLocalOf
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.input.nestedscroll.NestedScrollConnection
import androidx.compose.ui.input.nestedscroll.NestedScrollSource
import androidx.compose.ui.input.nestedscroll.nestedScroll
import androidx.compose.ui.layout.onSizeChanged
import androidx.compose.ui.platform.LocalView
import androidx.compose.ui.unit.Velocity
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.ui.window.Dialog
import androidx.compose.ui.window.DialogProperties
import androidx.compose.ui.window.DialogWindowProvider
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.launch

/**
 * 卡片弹层（二级菜单/弹窗）的统一外壳，手感对齐 iOS 的 sheet：
 * 遮罩淡入、卡片从屏幕底部整块滑上来，圆角只在上面两角，底部贴合屏幕；关闭时滑回去再卸载。
 *
 * 性能约束（上一版卡顿的根因是每帧重组整块内容）：
 * 1. 进度 p 只在 graphicsLayer 的绘制 lambda / drawBehind 里读，组合阶段一次都不读；
 * 2. 遮罩常驻组合，只改 alpha，不做 `if (p > 0)` 这种逐帧变化的分支；
 * 3. 卡片不做 alpha/缩放，只有平移，避免整块离屏合成。
 */
private val sheetEase = CubicBezierEasing(0.32f, 0.72f, 0f, 1f)

/**
 * 关掉系统给 Dialog 自带的那层压暗与窗口动画。
 *
 * 这里必须沿 parent 链一路往上找 [DialogWindowProvider]：Compose 的 Dialog 内容外面还包着
 * 一层容器，`LocalView.current.parent` / `rootView.parent` 都不一定正好是它，取不到的后果是
 * 静默失败 —— 系统那层 0.6 的黑一直挂着，和自绘遮罩叠成两层，关卡片时就成了"阴影半天不退"。
 * 除了 setDimAmount(0f)，再把 FLAG_DIM_BEHIND 清掉，双保险。
 */
internal fun killDialogChrome(view: android.view.View) {
    var node: android.view.View? = view
    while (node != null) {
        if (node is DialogWindowProvider) {
            node.window?.let { w ->
                w.clearFlags(android.view.WindowManager.LayoutParams.FLAG_DIM_BEHIND)
                w.setDimAmount(0f)
                w.setWindowAnimations(0)
                w.setBackgroundDrawable(android.graphics.drawable.ColorDrawable(android.graphics.Color.TRANSPARENT))
                w.decorView.setBackgroundColor(android.graphics.Color.TRANSPARENT)
            }
            return
        }
        node = node.parent as? android.view.View
    }
}

/** 必须放在 Dialog 的内容里调：此时 LocalView 才是弹层自己的视图树 */
@Composable
internal fun DialogChrome() {
    val view = LocalView.current
    DisposableEffect(Unit) {
        applyOnAttached(view) { killDialogChrome(view) }
        onDispose { }
    }
}

internal fun applyOnAttached(view: android.view.View, action: () -> Unit) {
    if (view.isAttachedToWindow) action() else view.post(action)
}


/**
 * 卡片拖拽关闭的共用状态：弹窗版 [AccSheetHost] 与整页版 [SheetSlide] 走完全同一套手感。
 *
 * 「全局下拉」的关键是不能只靠 [draggable]：手势落在卡片里的滚动区（参数页那种 verticalScroll、
 * 各种列表）时，滚动容器会先把指针吃掉，父级的 draggable 根本收不到事件，于是只有抓手条那一小条
 * 能拖动。所以这里同时挂一条 [NestedScrollConnection]：
 * - 列表没到顶时，下拉量归列表，行为与 iOS 一致；
 * - 列表到顶后剩下的下拉量转成卡片位移；
 * - 卡片已被拉出来时，上推先把它推回去，再交给列表滚。
 */
private class SheetDrag(private val scope: CoroutineScope) {
    var dragY by mutableFloatStateOf(0f)
    var cardH by mutableFloatStateOf(0f)
    var onCloseByDrag: () -> Unit = {}

    val dragState: DraggableState = DraggableState { d ->
        dragY = (dragY + d).coerceIn(0f, cardH.takeIf { it > 0f } ?: 0f)
    }

    fun settle(v: Float) {
        if (dragY > cardH * 0.18f || v > 900f) onCloseByDrag()
        else scope.launch { animate(dragY, 0f) { value, _ -> dragY = value } }
    }

    val nested: NestedScrollConnection = object : NestedScrollConnection {
        override fun onPreScroll(available: Offset, source: NestedScrollSource): Offset {
            if (available.y < 0f && dragY > 0f) {
                val d = (-available.y).coerceAtMost(dragY)
                dragY -= d
                return Offset(0f, -d)
            }
            return Offset.Zero
        }

        override fun onPostScroll(consumed: Offset, available: Offset, source: NestedScrollSource): Offset {
            if (available.y > 0f && cardH > 0f) {
                val d = available.y.coerceAtMost(cardH - dragY)
                if (d > 0f) {
                    dragY += d
                    return Offset(0f, d)
                }
            }
            return Offset.Zero
        }

        override suspend fun onPostFling(consumed: Velocity, available: Velocity): Velocity {
            if (dragY > 0f) settle(available.y)
            return Velocity.Zero
        }
    }
}

/** 让卡片内容里的「关闭 / 取消」走带动画的收起，而不是直接把弹层抽掉 */
val LocalAccSheetClose = compositionLocalOf<() -> Unit> { {} }

/** 卡片里的关闭按钮统一用它，收起动画才会走完 */
@Composable
fun sheetClose(): () -> Unit = LocalAccSheetClose.current

@Composable
fun AccSheetHost(
    onDismiss: () -> Unit,
    grabber: Boolean = false,
    maxHeightFraction: Float = 0.92f,
    cardColor: Color = Color.Unspecified,
    content: @Composable () -> Unit,
) {
    val scope = rememberCoroutineScope()
    val p = remember { Animatable(0f) }
    var closing by remember { mutableStateOf(false) }
    val drag = remember { SheetDrag(scope) }
    // 拖到底：卡片已经滑出屏幕，直接收窗口（不再跑一段看不见的 p 动画）
    SideEffect {
        drag.onCloseByDrag = {
            scope.launch {
                animate(drag.dragY, drag.cardH, animationSpec = tween(90)) { value, _ -> drag.dragY = value }
                drag.dragY = 0f
                closing = true
                p.snapTo(0f)
                onDismiss()
            }
        }
    }

    val close: () -> Unit = {
        if (!closing) {
            closing = true
            scope.launch {
                p.animateTo(0f, tween(220, easing = sheetEase))
                onDismiss()
            }
        }
    }

    LaunchedEffect(Unit) { p.animateTo(1f, tween(320, easing = sheetEase)) }

    Dialog(
        onDismissRequest = close,
        properties = DialogProperties(
            usePlatformDefaultWidth = false,
            decorFitsSystemWindows = false,
            dismissOnClickOutside = false,
        ),
    ) {
        DialogChrome()
        BoxWithConstraints(Modifier.fillMaxSize().imePadding()) {
            val cap = maxHeight * maxHeightFraction
            // 遮罩：点它等于取消
            Box(
                Modifier
                    .fillMaxSize()
                    .drawBehind { drawRect(Color.Black, alpha = 0.40f * p.value * (1f - (if (drag.cardH > 0f) drag.dragY / drag.cardH else 0f)).coerceIn(0f, 1f)) }
                    .clickable(
                        interactionSource = remember { MutableInteractionSource() },
                        indication = null,
                    ) { close() },
            )
            Column(
                Modifier
                    .align(Alignment.BottomCenter)
                    .fillMaxWidth()
                    .widthIn(max = 640.dp)
                    .heightIn(max = cap)
                    .onSizeChanged { drag.cardH = it.height.toFloat() }
                    .graphicsLayer { translationY = (1f - p.value) * drag.cardH + drag.dragY }
                    .draggable(
                        state = drag.dragState,
                        orientation = Orientation.Vertical,
                        onDragStopped = { v -> drag.settle(v) },
                    )
                    .nestedScroll(drag.nested)
                    .clip(RoundedCornerShape(topStart = 24.dp, topEnd = 24.dp))
                    .background(if (cardColor == Color.Unspecified) Acc.SheetBg else cardColor)
                    .navigationBarsPadding(),
            ) {
                if (grabber) {
                    Box(Modifier.fillMaxWidth().padding(top = 8.dp, bottom = 2.dp), contentAlignment = Alignment.Center) {
                        Box(
                            Modifier
                                .width(38.dp)
                                .height(4.dp)
                                .clip(RoundedCornerShape(50))
                                .background(Acc.Muted2.copy(alpha = 0.35f)),
                        )
                    }
                }
                androidx.compose.runtime.CompositionLocalProvider(LocalAccSheetClose provides close) {
                    content()
                }
            }
        }
    }
}

/**
 * 与 Material AlertDialog 同名参数的一层壳，落到卡片弹层上：
 * 全 App 的确认框、输入框、提示框都改用它，看起来、动起来就和 iOS 的 sheet 一致。
 */
@Composable
fun AccSheetDialog(
    onDismissRequest: () -> Unit,
    confirmButton: @Composable () -> Unit,
    modifier: Modifier = Modifier,
    dismissButton: @Composable (() -> Unit)? = null,
    icon: @Composable (() -> Unit)? = null,
    title: @Composable (() -> Unit)? = null,
    text: @Composable (() -> Unit)? = null,
    containerColor: Color = Color.Unspecified,
) {
    AccSheetHost(onDismiss = onDismissRequest, cardColor = containerColor) {
        Column(
            modifier
                .fillMaxWidth()
                .padding(start = 20.dp, end = 20.dp, top = 22.dp, bottom = 6.dp),
        ) {
            if (icon != null) {
                Box(Modifier.padding(bottom = 10.dp)) { icon() }
            }
            if (title != null) {
                Box(Modifier.padding(bottom = 10.dp)) { title() }
            }
            if (text != null) {
                Box(
                    Modifier
                        .weight(1f, fill = false)
                        .fillMaxWidth()
                        .verticalScroll(rememberScrollState()),
                ) { text() }
            }
            Row(
                Modifier.fillMaxWidth().padding(top = 14.dp, bottom = 4.dp),
                horizontalArrangement = Arrangement.End,
                verticalAlignment = Alignment.CenterVertically,
            ) {
                if (dismissButton != null) {
                    dismissButton()
                    Spacer(Modifier.width(6.dp))
                }
                confirmButton()
            }
        }
    }
}

/** 卡片里的标准「关闭」大按钮（联系作者 / 联系管理员这类） */
@Composable
fun SheetCloseButton(text: String = "关闭", onClick: () -> Unit) {
    Box(
        Modifier
            .fillMaxWidth()
            .height(44.dp)
            .clip(RoundedCornerShape(13.dp))
            .background(Acc.Muted2.copy(alpha = 0.14f))
            .clickable { onClick() },
        contentAlignment = Alignment.Center,
    ) { Text(text, fontSize = 14.sp, color = Acc.Muted) }
}

/**
 * 二级页的卡片式弹出（对齐 iOS 的 sheet）——设置里的每一行、核查记录、一键生成报告都走这里。
 *
 * 和弹窗版 [AccSheetHost] 的区别与共同点：
 * - 相同：都住在一层全屏 Dialog 里。以前二级页是画在「内容区」里的，底部 Tab 栏盖在卡片外面，
 *   报告页就露着 Tab 栏；放进 Dialog 后卡片和遮罩都压在整个窗口之上，Tab 栏、状态栏全被盖住。
 * - 不同：这里是整页高度（默认 94%），自带抓手条，滑入 320ms / 滑回 250ms。
 *
 * 下滑关闭（iOS 手感）：抓手条/空白处直接拖；内容是可滚动列表时，列表滚到顶再往下拉就带出卡片
 * （靠 nestedScroll 接住子列表没消费掉的下拉量），松手超过 18% 卡高或快速下甩就关掉。
 */
@Composable
fun SheetSlide(
    open: Boolean,
    modifier: Modifier = Modifier,
    dim: Float = 0.34f,
    heightFraction: Float = 0.94f,
    grabber: Boolean = true,
    cardColor: Color = Color.Unspecified,
    onDismiss: () -> Unit = {},
    onClosed: () -> Unit = {},
    // 系统返回键 / 返回手势先问这一层：返回 true 表示"我自己退了一级"，卡片就别关
    onBack: (() -> Boolean)? = null,
    root: @Composable BoxScope.() -> Unit,
    page: @Composable BoxScope.() -> Unit,
) {
    // 根页留在原地（不重建、不丢滚动位置），二级页在上面这层 Dialog 里滑上来
    Box(modifier.fillMaxSize()) { Box(Modifier.fillMaxSize(), content = root) }

    var visible by remember { mutableStateOf(open) }
    val p = remember { Animatable(0f) }
    var closing by remember { mutableStateOf(false) }
    val scope = rememberCoroutineScope()
    val drag = remember { SheetDrag(scope) }

    // 收窗口：卡片已经滑出去/淡完，这一下才真正把 Dialog 摘掉
    val finish: () -> Unit = {
        visible = false
        onClosed()
        onDismiss()
    }

    LaunchedEffect(open) {
        if (open) {
            closing = false
            drag.dragY = 0f
            if (!visible) {
                p.snapTo(0f)
                visible = true
            }
            p.animateTo(1f, tween(320, easing = sheetEase))
        } else if (visible && !closing) {
            closing = true
            p.animateTo(0f, tween(200, easing = sheetEase))
            finish()
        }
    }

    if (!visible) return

    // 拖到底关闭：卡片在动画结束时已经整块滑到屏幕外，此时立刻收窗口。
    // 不能再去走 LaunchedEffect 里那段 200ms 的 p 动画 —— 那段时间卡片早看不见了，
    // 窗口却还挂着（背景点不动、系统压暗也还在），用户看到的就是"卡片没了，界面顿半天、阴影半天不退"。
    SideEffect {
        drag.onCloseByDrag = {
            scope.launch {
                animate(drag.dragY, drag.cardH, animationSpec = tween(90)) { value, _ -> drag.dragY = value }
                drag.dragY = 0f
                p.snapTo(0f)
                closing = true
                finish()
            }
        }
    }

    Dialog(
        onDismissRequest = {
            // Dialog 会先吃掉返回键：这里先让业务侧退一级，退不动了才关卡片
            val handled = onBack?.invoke() == true
            if (!handled && !closing) {
                closing = true
                scope.launch {
                    p.animateTo(0f, tween(200, easing = sheetEase))
                    finish()
                }
            }
        },
        properties = DialogProperties(
            usePlatformDefaultWidth = false,
            decorFitsSystemWindows = false,
            dismissOnClickOutside = false,
        ),
    ) {
        DialogChrome()
        BoxWithConstraints(Modifier.fillMaxSize().imePadding()) {
            Box(
                Modifier
                    .fillMaxSize()
                    .drawBehind { drawRect(Color.Black, alpha = dim * p.value * (1f - (if (drag.cardH > 0f) drag.dragY / drag.cardH else 0f)).coerceIn(0f, 1f)) }
                    .clickable(
                        interactionSource = remember { MutableInteractionSource() },
                        indication = null,
                    ) {
                        if (!closing) {
                            closing = true
                            scope.launch {
                                p.animateTo(0f, tween(200, easing = sheetEase))
                                finish()
                            }
                        }
                    },
            )
            val cap = maxHeight * heightFraction
            Column(
                Modifier
                    .align(Alignment.BottomCenter)
                    .fillMaxWidth()
                    .widthIn(max = 640.dp)
                    .height(cap)
                    .onSizeChanged { drag.cardH = it.height.toFloat() }
                    .graphicsLayer { translationY = (1f - p.value) * size.height + drag.dragY }
                    .draggable(
                        state = drag.dragState,
                        orientation = Orientation.Vertical,
                        onDragStopped = { v -> drag.settle(v) },
                    )
                    .nestedScroll(drag.nested)
                    .clip(RoundedCornerShape(topStart = 24.dp, topEnd = 24.dp))
                    .background(if (cardColor == Color.Unspecified) Acc.SheetBg else cardColor)
                    // 卡片顶已经落在状态栏下面，页头自带的 statusBarsPadding 要吃掉，不然顶部多一块
                    .consumeWindowInsets(WindowInsets.statusBars)
                    .navigationBarsPadding(),
            ) {
                if (grabber) {
                    Box(Modifier.fillMaxWidth().padding(top = 8.dp, bottom = 2.dp), contentAlignment = Alignment.Center) {
                        Box(
                            Modifier
                                .width(38.dp)
                                .height(4.dp)
                                .clip(RoundedCornerShape(50))
                                .background(Acc.Muted2.copy(alpha = 0.35f)),
                        )
                    }
                }
                Box(Modifier.fillMaxWidth().weight(1f)) { page() }
            }
        }
    }
}

package com.acc.tb.ui

import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.core.FastOutSlowInEasing
import androidx.compose.animation.core.RepeatMode
import androidx.compose.animation.core.animateFloat
import androidx.compose.animation.core.infiniteRepeatable
import androidx.compose.animation.core.rememberInfiniteTransition
import androidx.compose.animation.core.tween
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.Image
import androidx.compose.foundation.ExperimentalFoundationApi
import androidx.compose.foundation.background
import androidx.compose.foundation.basicMarquee
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.gestures.detectTapGestures
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.interaction.collectIsFocusedAsState
import androidx.compose.foundation.interaction.collectIsPressedAsState
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.imePadding
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.focus.onFocusChanged
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalSoftwareKeyboardController
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.text.input.PasswordVisualTransformation
import androidx.compose.ui.text.input.VisualTransformation
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.acc.tb.R
import com.acc.tb.data.Prefs
import com.acc.tb.web.SessionVault
import com.acc.tb.web.WebSession
import kotlinx.coroutines.delay
import org.json.JSONObject

private val Blue = Color(0xFF1A5CD1)
private val BlueLight = Color(0xFF4D8FF2)
private val Ink = Color(0xFF1C2436)
private val Line = Color(0xFFE3E8F0)
private val Dim = Color(0xFF6B7480)

private enum class Field { Account, Pwd }

/**
 * 原生登录页（对齐 iOS LoginView）：品牌行 + 公告跑马灯 + 账号 / 密码（带明文眼睛）
 * + 记住密码 + 登录按钮 + 服务端版本 + 提示 + 联系管理员 + 页脚（呼吸点 + 运行时长）+ IPv6 徽标。
 */
@Composable
fun LoginScreen(
    session: WebSession,
    prefs: Prefs,
    onLoggedIn: (JSONObject) -> Unit,
) {
    val ctx = LocalContext.current
    val info = remember { LoginInfo() }
    val kb = LocalSoftwareKeyboardController.current

    var account by remember { mutableStateOf(prefs.account) }
    // 只有上次主动勾了「记住密码」才预填；没勾过就是空的
    var pwd by remember { mutableStateOf(if (prefs.remember) prefs.password else SessionVault.pwd) }
    // 勾选状态沿用上次主动的选择；从没勾过就是未勾选
    var remember by remember { mutableStateOf(prefs.remember) }
    var showPwd by remember { mutableStateOf(false) }
    var loading by remember { mutableStateOf(false) }
    var error by remember { mutableStateOf("") }
    var forceAsk by remember { mutableStateOf(false) }
    var showContact by remember { mutableStateOf(false) }
    var focus by remember { mutableStateOf<Field?>(null) }

    val accFocus = remember { FocusRequester() }
    val pwdFocus = remember { FocusRequester() }

    // 站点信息：探活 + 品牌 + 公告；失联时 4 秒一轮、在线 12 秒一轮重试
    LaunchedEffect(Unit) {
        info.start(session)
        // 品牌与公告走 WebView 同源请求，得等常驻 WebView 把站点页加载起来再拉；
        // 进来时它可能还在 about:blank，所以这里退避重试几次
        var tries = 0
        while (tries < 20 && !session.ready) {
            delay(250)
            tries++
        }
        if (session.ready) {
            info.loadBrand(session)
            info.loadNotice(session)
        }
        var tick = 0
        while (true) {
            delay(1000)
            tick++
            if (tick % (if (info.online) 12 else 4) == 0) info.ping()
        }
    }
    // 秒表：页脚运行时长
    var now by remember { mutableStateOf(System.currentTimeMillis()) }
    LaunchedEffect(Unit) {
        while (true) {
            now = System.currentTimeMillis()
            delay(1000)
        }
    }

    val latestAccount by rememberUpdatedState(account)
    val latestPwd by rememberUpdatedState(pwd)
    val latestRemember by rememberUpdatedState(remember)

    fun doLogin(force: Boolean = false) {
        if (loading) return
        val a = latestAccount.trim()
        val p = latestPwd
        if (a.isEmpty() || p.isEmpty()) {
            error = "请输入账号和密码"
            return
        }
        focus = null
        kb?.hide()
        loading = true
        error = ""
        session.login(a, p, force = force) { status, body ->
            val ok = (status == 200 || status == 201) && body.optBoolean("ok", false)
            if (ok) {
                prefs.account = a
                prefs.remember = latestRemember
                prefs.password = if (latestRemember) p else ""
                prefs.lastUser = body.optString("name", a)
                prefs.role = body.optString("role", "")
                // 密码只在内存里留一份，供本次运行内掉线自动补登（不落盘，退出即清）
                SessionVault.remember(body.optString("name", a), p)
                loading = false
                onLoggedIn(body)
            } else {
                loading = false
                if (!force && (body.has("needForce") || body.optString("msg").contains("其他设备"))) {
                    forceAsk = true
                    return@login
                }
                error = when {
                    body.optString("msg").isNotBlank() -> body.optString("msg")
                    status == 401 -> "账号或密码不正确"
                    status < 0 -> "网络异常，请检查后重试"
                    else -> "登录失败（$status）"
                }
            }
        }
    }

    BoxWithConstraints(Modifier.fillMaxSize()) {
        val editing = focus != null
        val pageMinHeight = maxHeight

        // 背景：白 → 浅蓝渐变 + 两团淡蓝光斑（iOS lightBackground）
        Box(
            Modifier.fillMaxSize().background(
                Brush.verticalGradient(listOf(Color.White, Color(0xFFE6F0FF))),
            ),
        )
        Canvas(Modifier.fillMaxSize()) {
            val r1 = size.width * 0.95f
            val c1 = Offset(size.width * 0.2f, size.height * 0.72f)
            drawCircle(
                brush = Brush.radialGradient(
                    listOf(Color(0xFF5B99F5).copy(alpha = 0.16f), Color.Transparent),
                    center = c1, radius = r1,
                ),
                radius = r1, center = c1,
            )
            val r2 = size.width * 0.75f
            val c2 = Offset(size.width * 0.9f, size.height * 0.18f)
            drawCircle(
                brush = Brush.radialGradient(
                    listOf(Color(0xFF8CC0FF).copy(alpha = 0.14f), Color.Transparent),
                    center = c2, radius = r2,
                ),
                radius = r2, center = c2,
            )
        }

        Column(
            Modifier
                .fillMaxSize()
                .verticalScroll(rememberScrollState())
                .imePadding()
                .pointerInput(Unit) {
                    detectTapGestures { focus = null; kb?.hide() }
                },
        ) {
            Column(
                Modifier
                    .fillMaxWidth()
                    .heightIn(min = if (editing) 0.dp else pageMinHeight - 8.dp)
                    .padding(horizontal = 24.dp, vertical = if (editing) 14.dp else 20.dp),
                verticalArrangement = if (editing) Arrangement.Top else Arrangement.Center,
            ) {
                // 品牌行
                Row(verticalAlignment = Alignment.CenterVertically) {
                    Image(
                        painter = painterResource(R.drawable.login_mark),
                        contentDescription = info.siteName,
                        modifier = Modifier.height(46.dp),
                    )
                    Spacer(Modifier.width(12.dp))
                    Column {
                        Text(
                            info.siteName,
                            fontSize = 25.sp,
                            fontWeight = FontWeight.Bold,
                            color = Ink,
                            maxLines = 1,
                            overflow = TextOverflow.Ellipsis,
                        )
                        Spacer(Modifier.height(3.dp))
                        Text(info.subtitle, fontSize = 11.sp, color = Dim)
                    }
                }

                // 公告跑马灯
                if (info.noticeOn && info.noticeText.isNotEmpty()) {
                    Spacer(Modifier.height(16.dp))
                    NoticeBar(label = info.noticeLabel, text = info.noticeText)
                }

                Spacer(Modifier.height(22.dp))
                LoginField(
                    label = "账号 / 用户名",
                    value = account,
                    onChange = { account = it },
                    placeholder = "请输入账号或用户名",
                    glyph = "person",
                    focused = focus == Field.Account,
                    modifier = Modifier.focusRequester(accFocus)
                        .onFocusChanged { if (it.isFocused) focus = Field.Account },
                    keyboardType = KeyboardType.Text,
                    imeAction = ImeAction.Next,
                    onDone = { pwdFocus.requestFocus() },
                    onFocus = { focus = Field.Account },
                )

                Spacer(Modifier.height(14.dp))
                LoginField(
                    label = "密码",
                    value = pwd,
                    onChange = { pwd = it },
                    placeholder = "请输入密码",
                    glyph = "lock",
                    focused = focus == Field.Pwd,
                    modifier = Modifier.focusRequester(pwdFocus)
                        .onFocusChanged { if (it.isFocused) focus = Field.Pwd },
                    keyboardType = KeyboardType.Password,
                    imeAction = ImeAction.Done,
                    onDone = { doLogin() },
                    onFocus = { focus = Field.Pwd },
                    secret = !showPwd,
                    trailing = {
                        EyeToggle(open = showPwd) { showPwd = !showPwd }
                    },
                )

                Spacer(Modifier.height(12.dp))
                // 记住密码
                Row(
                    Modifier
                        .fillMaxWidth()
                        .clickable(
                            interactionSource = remember { MutableInteractionSource() },
                            indication = null,
                        ) {
                            remember = !remember
                            prefs.remember = remember
                            if (!remember) {
                                prefs.password = ""
                                pwd = ""
                            }
                        },
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    Box(
                        Modifier
                            .size(22.dp)
                            .clip(RoundedCornerShape(6.dp))
                            .background(if (remember) BlueLight else Color.White, RoundedCornerShape(6.dp))
                            .border(1.dp, if (remember) Color.Transparent else Line, RoundedCornerShape(6.dp)),
                        contentAlignment = Alignment.Center,
                    ) {
                        if (remember) Text("✓", color = Color.White, fontSize = 13.sp, fontWeight = FontWeight.Bold)
                    }
                    Spacer(Modifier.width(9.dp))
                    Text("记住密码", fontSize = 15.sp, color = Dim)
                }
                Spacer(Modifier.height(6.dp))
                Text(
                    if (remember) "本机长期保持登录：只有主动退出登录或服务器重启后才需要重新登录。"
                    else "未勾选时不保存密码，每次打开 App 需要重新登录。",
                    fontSize = 11.5.sp,
                    color = Dim,
                    lineHeight = 16.sp,
                )

                Spacer(Modifier.height(14.dp))
                // 登录按钮
                Box(
                    Modifier
                        .fillMaxWidth()
                        .height(56.dp)
                        .shadow(10.dp, RoundedCornerShape(15.dp), ambientColor = Blue, spotColor = Blue)
                        .clip(RoundedCornerShape(15.dp))
                        .background(Brush.linearGradient(listOf(BlueLight, Blue)))
                        .clickable(enabled = !loading) { doLogin() },
                    contentAlignment = Alignment.Center,
                ) {
                    if (loading) {
                        CircularProgressIndicator(Modifier.size(22.dp), strokeWidth = 2.4.dp, color = Color.White)
                    } else {
                        Text("登 录", color = Color.White, fontSize = 18.sp, fontWeight = FontWeight.Bold)
                    }
                }

                if (error.isNotBlank()) {
                    Spacer(Modifier.height(12.dp))
                    Text(
                        error,
                        fontSize = 13.sp,
                        color = Color(0xFFD6403A),
                        textAlign = TextAlign.Center,
                        modifier = Modifier.fillMaxWidth(),
                    )
                }

                Spacer(Modifier.height(18.dp))
                Text(
                    "服务端版本：${info.versionDisplay}",
                    fontSize = 13.sp,
                    fontWeight = FontWeight.SemiBold,
                    color = if (info.versionLive) Color(0xFF1F9E59) else Color(0xFFCC4B40),
                    textAlign = TextAlign.Center,
                    modifier = Modifier.fillMaxWidth(),
                )
                Spacer(Modifier.height(10.dp))
                Text(
                    "普通用户请联系管理员添加；登录后可在设置里修改用户名与密码。",
                    fontSize = 12.sp,
                    color = Dim,
                    textAlign = TextAlign.Center,
                    lineHeight = 17.sp,
                    modifier = Modifier.fillMaxWidth(),
                )
                Spacer(Modifier.height(14.dp))
                Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.Center) {
                    Box(
                        Modifier
                            .clip(RoundedCornerShape(50))
                            .background(Color.White)
                            .border(1.dp, Color(0xFFC7DBFA), RoundedCornerShape(50))
                            .clickable { showContact = true }
                            .height(42.dp)
                            .padding(horizontal = 22.dp),
                        contentAlignment = Alignment.Center,
                    ) {
                        Text("联系管理员", fontSize = 14.sp, fontWeight = FontWeight.Medium, color = Blue)
                    }
                }

                Spacer(Modifier.height(18.dp))
                if (info.foot.isNotEmpty()) {
                    Text(
                        info.foot,
                        fontSize = 12.sp,
                        color = Dim,
                        textAlign = TextAlign.Center,
                        modifier = Modifier.fillMaxWidth(),
                    )
                    Spacer(Modifier.height(8.dp))
                }
                Row(
                    Modifier.fillMaxWidth(),
                    horizontalArrangement = Arrangement.Center,
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    BreathingDot(on = info.online)
                    Spacer(Modifier.width(7.dp))
                    Text(
                        if (info.online) info.uptimeText(now) else "站点失联，努力连接中…",
                        fontSize = 12.sp,
                        color = if (info.online) Dim else Color(0xFFCC4740),
                    )
                }
            }
        }

        // 底部 IPv6 徽标（键盘收起时才显示，与 iOS 一致）
        AnimatedVisibility(
            visible = !editing,
            enter = fadeIn(tween(180)),
            exit = fadeOut(tween(180)),
            modifier = Modifier.align(Alignment.BottomCenter).navigationBarsPadding().padding(bottom = 12.dp),
        ) {
            Ipv6Pill()
        }

        // 键盘上方悬浮「收起键盘」
        AnimatedVisibility(
            visible = editing,
            enter = fadeIn(tween(180)),
            exit = fadeOut(tween(180)),
            modifier = Modifier
                .align(Alignment.BottomEnd)
                .navigationBarsPadding()
                .padding(end = 18.dp, bottom = 10.dp),
        ) {
            Box(
                Modifier
                    .size(46.dp)
                    .clip(CircleShape)
                    .background(Acc.Surface.copy(alpha = 0.94f))
                    .border(0.8.dp, Line, CircleShape)
                    .clickable { focus = null; kb?.hide() },
                contentAlignment = Alignment.Center,
            ) {
                Canvas(Modifier.size(18.dp)) {
                    val w = size.width
                    val h = size.height
                    val p = Path().apply {
                        moveTo(w * 0.18f, h * 0.38f)
                        lineTo(w * 0.5f, h * 0.66f)
                        lineTo(w * 0.82f, h * 0.38f)
                    }
                    drawPath(p, color = Blue, style = Stroke(width = 2.dp.toPx(), cap = StrokeCap.Round))
                }
            }
        }

        // 登录中：全屏 compact 启动页（iOS 同样是盖一层「登录中」）
        AnimatedVisibility(visible = loading, enter = fadeIn(tween(160)), exit = fadeOut(tween(200))) {
            SplashView(caption = "登录中", compact = true)
        }
    }

    if (showContact) ContactAdminDialog { showContact = false }

    if (forceAsk) {
        AccSheetHost(onDismiss = { forceAsk = false }, grabber = true) {
            Column(
                Modifier
                    .fillMaxWidth()
                    .padding(start = 20.dp, end = 20.dp, top = 22.dp, bottom = 20.dp),
                horizontalAlignment = Alignment.CenterHorizontally,
            ) {
                Text("该账号已在其他设备登录", fontSize = 16.sp, fontWeight = FontWeight.SemiBold, color = Acc.Ink)
                Spacer(Modifier.height(8.dp))
                Text(
                    "继续登录会把另一台设备挤下线，那台设备上的登录会自动退出。",
                    fontSize = 12.5.sp, color = Acc.Muted, textAlign = TextAlign.Center, lineHeight = 18.sp,
                )
                Spacer(Modifier.height(16.dp))
                Row(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                    Box(
                        Modifier
                            .weight(1f).height(42.dp)
                            .clip(RoundedCornerShape(12.dp))
                            .background(Acc.Muted2.copy(alpha = 0.14f))
                            .clickable { forceAsk = false },
                        contentAlignment = Alignment.Center,
                    ) { Text("取消", fontSize = 14.sp, color = Acc.Muted) }
                    Box(
                        Modifier
                            .weight(1f).height(42.dp)
                            .clip(RoundedCornerShape(12.dp))
                            .background(Acc.Brand)
                            .clickable { forceAsk = false; doLogin(force = true) },
                        contentAlignment = Alignment.Center,
                    ) { Text("强制登录", fontSize = 14.sp, color = Color.White, fontWeight = FontWeight.Medium) }
                }
            }
        }
    }
}

/** 公告条：左侧「公告」+ 中间跑马灯（对齐 iOS noticeBar） */
@OptIn(ExperimentalFoundationApi::class)
@Composable
private fun NoticeBar(label: String, text: String) {
    Row(
        Modifier
            .fillMaxWidth()
            .height(46.dp)
            .clip(RoundedCornerShape(14.dp))
            .background(Color(0xFFFEF6E7))
            .border(0.8.dp, Color(0xFFF2DBAE), RoundedCornerShape(14.dp))
            .padding(horizontal = 12.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Text(label, fontSize = 13.sp, fontWeight = FontWeight.SemiBold, color = Color(0xFFB3700F))
        Spacer(Modifier.width(10.dp))
        Text(
            text,
            fontSize = 13.sp,
            fontWeight = FontWeight.SemiBold,
            color = Color(0xFFAD6E17),
            maxLines = 1,
            softWrap = false,
            modifier = Modifier.weight(1f).basicMarquee(iterations = Int.MAX_VALUE),
        )
    }
}

/** 单个输入块：上方标签 + 54dp 圆角框（图标 / 输入 / 可选右侧按钮） */
@Composable
private fun LoginField(
    label: String,
    value: String,
    onChange: (String) -> Unit,
    placeholder: String,
    glyph: String,
    focused: Boolean,
    modifier: Modifier = Modifier,
    keyboardType: KeyboardType = KeyboardType.Text,
    imeAction: ImeAction = ImeAction.Next,
    onDone: () -> Unit = {},
    onFocus: () -> Unit = {},
    secret: Boolean = false,
    trailing: @Composable (() -> Unit)? = null,
) {
    val interaction = remember { MutableInteractionSource() }
    val isFocused by interaction.collectIsFocusedAsState()
    Column {
        Text(label, fontSize = 13.sp, fontWeight = FontWeight.SemiBold, color = Dim)
        Spacer(Modifier.height(7.dp))
        Row(
            Modifier
                .fillMaxWidth()
                .height(54.dp)
                .clip(RoundedCornerShape(14.dp))
                .background(Color.White)
                .border(
                    if (isFocused) 1.4.dp else 0.9.dp,
                    if (isFocused) BlueLight.copy(alpha = 0.75f) else Line,
                    RoundedCornerShape(14.dp),
                )
                .padding(horizontal = 14.dp),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            AccGlyph(glyph, Dim, 18.dp)
            Spacer(Modifier.width(10.dp))
            Box(Modifier.weight(1f), contentAlignment = Alignment.CenterStart) {
                if (value.isEmpty()) {
                    Text(placeholder, fontSize = 16.sp, color = Color(0xFFA9B2BF), maxLines = 1)
                }
                BasicTextField(
                    value = value,
                    onValueChange = onChange,
                    singleLine = true,
                    interactionSource = interaction,
                    textStyle = TextStyle(fontSize = 16.sp, color = Ink),
                    cursorBrush = SolidColor(Blue),
                    visualTransformation = if (secret) PasswordVisualTransformation() else VisualTransformation.None,
                    keyboardOptions = KeyboardOptions(keyboardType = keyboardType, imeAction = imeAction),
                    keyboardActions = KeyboardActions(onDone = { onDone() }, onNext = { onDone() }),
                    modifier = modifier.fillMaxWidth().onFocusChanged { if (it.isFocused) onFocus() },
                )
            }
            if (trailing != null) {
                Spacer(Modifier.width(6.dp))
                trailing()
            }
        }
    }
}

/** 页脚呼吸点（绿=在线，红=失联重连中） */
@Composable
private fun BreathingDot(on: Boolean) {
    val color = if (on) Color(0xFF28B870) else Color(0xFFDB453B)
    val t = rememberInfiniteTransition(label = "breath")
    val p by t.animateFloat(
        initialValue = 0f,
        targetValue = 1f,
        animationSpec = infiniteRepeatable(tween(1500, easing = FastOutSlowInEasing), RepeatMode.Reverse),
        label = "pulse",
    )
    Canvas(Modifier.size(14.dp)) {
        val c = Offset(size.width / 2, size.height / 2)
        drawCircle(color.copy(alpha = 0.28f * (1f - p) + 0.06f), radius = size.minDimension * (0.29f + 0.24f * p), center = c)
        drawCircle(color, radius = size.minDimension * 0.21f, center = c)
    }
}

/** 底部 IPv6 徽标 */
@Composable
fun Ipv6Pill() {
    val ctx = LocalContext.current
    var on by remember { mutableStateOf(hasIpv6(ctx)) }
    LaunchedEffect(Unit) {
        while (true) {
            on = hasIpv6(ctx)
            delay(3000)
        }
    }
    Row(
        Modifier
            .clip(RoundedCornerShape(50))
            .background(Color.White.copy(alpha = 0.85f))
            .border(0.8.dp, Line, RoundedCornerShape(50))
            .height(26.dp)
            .padding(horizontal = 12.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(6.dp),
    ) {
        AccGlyph("antenna", if (on) Blue else Color(0xFF9EA6B3), 12.dp, 1.6f)
        Text(
            "IPv6",
            fontSize = 12.sp,
            fontWeight = FontWeight.SemiBold,
            color = if (on) Blue else Color(0xFF9EA6B3),
        )
    }
}

/** 眼睛图标：睁开＝明文（带瞳孔），闭眼＝密文（一道斜杠） */
@Composable
private fun EyeIcon(open: Boolean, tint: Color) {
    Canvas(Modifier.size(22.dp)) {
        val w = size.width
        val h = size.height
        val sw = 1.8.dp.toPx()
        val outline = Path().apply {
            moveTo(w * 0.07f, h * 0.5f)
            quadraticTo(w * 0.5f, h * 0.06f, w * 0.93f, h * 0.5f)
            quadraticTo(w * 0.5f, h * 0.94f, w * 0.07f, h * 0.5f)
            close()
        }
        drawPath(outline, color = tint, style = Stroke(width = sw))
        if (open) {
            drawCircle(tint, radius = h * 0.145f, center = Offset(w * 0.5f, h * 0.5f))
        } else {
            drawLine(
                color = tint,
                start = Offset(w * 0.14f, h * 0.86f),
                end = Offset(w * 0.86f, h * 0.14f),
                strokeWidth = sw,
                cap = StrokeCap.Round,
            )
        }
    }
}

/**
 * 密码明文切换：40dp 圆形热区、无默认水波纹。
 * 默认 ripple 按方块边界画，会在输入框右端留下一个方形阴影，这里只做一圈淡蓝底。
 */
@Composable
private fun EyeToggle(open: Boolean, onClick: () -> Unit) {
    val interaction = remember { MutableInteractionSource() }
    val pressed by interaction.collectIsPressedAsState()
    Box(
        Modifier
            .size(40.dp)
            .clip(CircleShape)
            .background(
                when {
                    pressed -> Blue.copy(alpha = 0.12f)
                    open -> Blue.copy(alpha = 0.06f)
                    else -> Color.Transparent
                },
            )
            .clickable(interactionSource = interaction, indication = null, onClick = onClick),
        contentAlignment = Alignment.Center,
    ) {
        EyeIcon(open = open, tint = if (open || pressed) Blue else Color(0xFF9AA3B0))
    }
}

package com.acc.tb.ui

import android.app.Activity
import android.content.Context
import android.content.ContextWrapper
import android.content.Intent
import android.net.Uri
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.windowInsetsTopHeight
import androidx.compose.foundation.layout.statusBars
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Edit
import androidx.compose.material.icons.filled.Info
import androidx.compose.material.icons.filled.List
import androidx.compose.material.icons.filled.Menu
import androidx.compose.material.icons.filled.Search
import androidx.compose.material.icons.filled.Settings
import androidx.compose.material3.Divider
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableLongStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.acc.tb.BuildConfig
import com.acc.tb.data.Prefs
import com.acc.tb.ui.admin.AdminRecordsScreen
import com.acc.tb.web.WebSession

private data class NavItem(
    val title: String,
    val sub: String,
    val icon: ImageVector,
    val desc: String,
    val native: Boolean, // true = 设置/诊断这类已在本地实现的页
    val key: String = "",
)

private val tabs = listOf(
    NavItem(
        "附表核查",
        "19 张表编码一致性、金额勾稽、规模与物资自检",
        Icons.Filled.Search,
        "选一份 .xlsx 报告附表，9 组判定在本机完成。",
        true,
        key = "chk",
    ),
    NavItem(
        "报告核对",
        "报告正文与附表逐项核对",
        Icons.Filled.Edit,
        "选报告正文与附表，逐项比对送审金额、项目数与费用明细。",
        true,
        key = "cmp",
    ),
    NavItem(
        "文件管理",
        "导入的附表与生成的报告",
        Icons.Filled.List,
        "核查结果、附表原件、报告、压缩包与安装包的浏览、预览、另存与清理。",
        true,
        key = "files",
    ),
    NavItem(
        "设置",
        "账号、站点与本地数据",
        Icons.Filled.Settings,
        "账号、外观、站点管理、诊断与记录、关于与更新",
        true,
        key = "settings",
    ),
)

@Composable
fun RootScreen(prefs: Prefs, user: String, session: WebSession, onLogout: () -> Unit) {
    var selected by remember { mutableIntStateOf(0) }
    var repOpen by remember { mutableStateOf(false) }
    var setSub by remember { mutableStateOf(false) }
    // 子页（送审金额一致性 / 全部记录 / 文件预览 / 设置卡片）打开时置 true：
    // 底栏要跟着藏起来（iOS push 后也是藏底栏），否则会压在这些页的底部按钮上
    var immersive by remember { mutableStateOf(false) }
    val current = tabs[selected]
    // 设置子页自带返回栏：此时不画外层大标题（iOS push 后一致）
    // 设置子页、核查的二级页（送审金额一致性 / 全部记录）都自带返回栏 → 隐藏外层大标题
    val showTop = !setSub

    // 系统返回（右滑 / 返回键）：四个主页面统一成「再滑一次返回桌面」——
    // 第一次只提示，2 秒内再滑一次才真的回桌面（iOS 那边是 push 进导航栈，安卓没有可退的栈，
    // 以前是另外三个页签直接跳回「附表核查」，跟核查首页的退出行为不一致，这里拉平）。
    val ctx = LocalContext.current
    var lastBackAt by remember { mutableLongStateOf(0L) }
    var backHint by remember { mutableStateOf<String?>(null) }
    androidx.activity.compose.BackHandler(enabled = true) {
        if (immersive) {
            // 子页自己有返回处理（关卡片 / 退预览），这里什么都不做，别把 App 退掉
        } else if (repOpen) {
            repOpen = false
        } else {
            val now = android.os.SystemClock.elapsedRealtime()
            if (now - lastBackAt in 1..2000) {
                lastBackAt = 0L
                backHint = null
                ctx.findActivity()?.moveTaskToBack(true)
            } else {
                lastBackAt = now
                backHint = "再滑一次返回桌面"
            }
        }
    }
    // 切页签时清掉沉浸态：子页是随页签一起卸载的，它没机会再回调一次 false
    androidx.compose.runtime.LaunchedEffect(selected) { immersive = false }

    // 提示自己收：2 秒后消失（和上面那次判断窗口对齐）
    androidx.compose.runtime.LaunchedEffect(backHint) {
        if (backHint != null) {
            kotlinx.coroutines.delay(2000)
            backHint = null
        }
    }

    // 全局轻提示（对齐 iOS ToastHub）：核查、导出这类动作的结果统一从底部浮出
    var toastText by remember { mutableStateOf<String?>(null) }
    androidx.compose.runtime.LaunchedEffect(com.acc.tb.chk.ChkCenter.toast) {
        val t = com.acc.tb.chk.ChkCenter.toast ?: return@LaunchedEffect
        toastText = t
        kotlinx.coroutines.delay(2000)
        toastText = null
        com.acc.tb.chk.ChkCenter.toast = null
    }

    AccBackground {
        BoxWithConstraints(Modifier.fillMaxSize()) {
            val wide = maxWidth >= 700.dp
            // 大标题栏：iOS 是把它放在 ScrollView 首项里、跟页面一起上滑；安卓手机端照这个口径，
            // 由各页把它当滚动列表的第一项渲染（所以这里做成一个 header 插槽传给页面）。
            val noHeader: @Composable () -> Unit = {}
            val header: @Composable () -> Unit = {
                TopBar(
                    title = current.title,
                    subtitle = if (current.key == "chk") chkSubtitle() else current.sub,
                    embedded = true,
                )
            }
            val content: @Composable (top: @Composable () -> Unit) -> Unit = { top ->
                when (current.key) {
                    "chk" -> SheetSlide(
                        open = repOpen,
                        modifier = Modifier.fillMaxSize(),
                        onDismiss = { repOpen = false },
                        root = {
                            ChkScreen(
                                session, user, { repOpen = true }, { setSub = it }, top,
                                onImmersive = { immersive = it },
                            )
                        },
                        page = { RepScreen(session, user) { repOpen = false } },
                    )
                    "cmp" -> CmpScreen(session, top)
                    "files" -> FilesScreen(top, onImmersive = { immersive = it })
                    else -> SettingsScreen(
                        prefs, user, session, onLogout,
                        header = top,
                        onSubPage = { setSub = it },
                        onImmersive = { immersive = it },
                    )
                }
            }
            if (wide) {
                Row(Modifier.fillMaxSize().navigationBarsPadding()) {
                    Sidebar(
                        prefs = prefs,
                        user = user,
                        selected = selected,
                        onSelect = { selected = it; repOpen = false },
                        modifier = Modifier.width(258.dp).fillMaxHeight(),
                    )
                    Column(Modifier.weight(1f)) {
                        if (showTop) {
                            // 一键生成报告是盖在上面的卡片，根页标题不能被它改掉（否则背景里"附表核查"会变成"一键生成报告"）
                            TopBar(
                                title = current.title,
                                subtitle = if (current.key == "chk") chkSubtitle() else current.sub,
                            )
                        }
                        // 宽屏标题固定在内容区顶部，页面不再重复渲染 header
                        Box(Modifier.weight(1f)) { content {} }
                    }
                }
            } else {
                // 手机端：页面铺满整屏（内容一直画到屏幕最底下），底栏是浮在上面的一层，
                // 和 iOS 26 以下一样——内容从卡片底下滚过去，而不是被底栏切掉一条。
                Box(Modifier.fillMaxSize()) {
                    content(if (showTop) header else noHeader)
                    if (showTop) StatusScrim(Modifier.align(Alignment.TopCenter))
                    // 二级页（送审金额一致性 / 全部记录 / 文件预览 / 设置卡片）打开时藏起底栏，与 iOS push 后一致
                    if (!setSub && !immersive && !repOpen) {
                        BottomTabs(
                            selected,
                            onSelect = { selected = it; repOpen = false; setSub = false },
                            modifier = Modifier.align(Alignment.BottomCenter),
                        )
                    }
                }
            }
            // 「再滑一次返回桌面」：和 Toast 同一版式，浮在 Tab 栏上方
            backHint?.let { h ->
                Box(
                    Modifier
                        .align(Alignment.BottomCenter)
                        .navigationBarsPadding()
                        .padding(bottom = if (immersive || repOpen) 28.dp else 84.dp),
                ) {
                    Text(
                        h,
                        fontSize = 12.5.sp,
                        color = Color.White,
                        modifier = Modifier
                            .clip(RoundedCornerShape(50))
                            .background(Color(0xE61B2433))
                            .padding(horizontal = 16.dp, vertical = 9.dp),
                    )
                }
            }
            toastText?.let { t ->
                // 底栏加高到 64 后，提示条要跟它一起往上让，避免压在浮岛上
                Box(
                    Modifier
                        .align(Alignment.BottomCenter)
                        .navigationBarsPadding()
                        .padding(bottom = 84.dp)
                ) {
                    Text(
                        t,
                        fontSize = 12.5.sp,
                        color = Color.White,
                        modifier = Modifier
                            .clip(RoundedCornerShape(50))
                            .background(Color(0xE61B2433))
                            .padding(horizontal = 16.dp, vertical = 9.dp),
                    )
                }
            }
        }
    }
}

/**
 * 底部 Tab：对齐 iOS 26 以下的 TabsHost.legacyTabs + MainTabBar。
 *
 * iOS 26 以下不是透明玻璃，是一张不透明的白色浮岛卡：
 * 总高 64（内边距 6 + 格子 52）、左右边距 16、距底 8、圆角 24、
 * 白→#F8FBFF 的极浅竖向渐变、1pt 白描边 + 一层很轻的投影（black 5%、r8、y3）。
 * 4 个等宽格子；选中格是 12% 品牌蓝底（圆角 18）+ 品牌蓝图标文字，
 * 未选中是灰图标文字，文字统一 10 半粗、图标上方留 3 的间距。
 */
@Composable
private fun BottomTabs(selected: Int, onSelect: (Int) -> Unit, modifier: Modifier = Modifier) {
    val dark = com.acc.tb.data.AppTheme.dark
    val shape = RoundedCornerShape(24.dp)
    Row(
        modifier
            .fillMaxWidth()
            .navigationBarsPadding()
            .padding(start = 16.dp, end = 16.dp, bottom = 8.dp)
            .shadow(
                elevation = 8.dp,
                shape = shape,
                clip = false,
                ambientColor = Color.Black.copy(alpha = 0.05f),
                spotColor = Color.Black.copy(alpha = 0.05f),
            )
            .clip(shape)
            .background(
                Brush.verticalGradient(
                    if (dark) listOf(Color(0xFF1A2432), Color(0xFF141C28))
                    else listOf(Color.White, Color(0xFFF8FBFF)),
                )
            )
            .border(
                1.dp,
                if (dark) Acc.Border.copy(alpha = 0.9f) else Color.White.copy(alpha = 0.45f),
                shape,
            )
            .padding(6.dp)
            .height(52.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(4.dp),
    ) {
        tabs.forEachIndexed { i, item ->
            val on = i == selected
            Column(
                Modifier
                    .weight(1f)
                    .fillMaxHeight()
                    .clip(RoundedCornerShape(18.dp))
                    .background(if (on) Acc.Brand.copy(alpha = 0.12f) else Color.Transparent)
                    .clickable { onSelect(i) },
                horizontalAlignment = Alignment.CenterHorizontally,
                verticalArrangement = Arrangement.Center,
            ) {
                TabGlyph(
                    when (i) {
                        0 -> TabIcon.Stack
                        1 -> TabIcon.DocSearch
                        2 -> TabIcon.Folder
                        else -> TabIcon.Gear
                    },
                    tint = if (on) Acc.Brand else Acc.Muted,
                    size = 20.dp,
                    selected = on,
                )
                Spacer(Modifier.height(3.dp))
                Text(
                    item.title,
                    fontSize = 10.sp,
                    fontWeight = FontWeight.SemiBold,
                    color = if (on) Acc.Brand else Acc.Muted,
                    maxLines = 1,
                )
            }
        }
    }
}

@Composable
private fun Sidebar(
    prefs: Prefs,
    user: String,
    selected: Int,
    onSelect: (Int) -> Unit,
    modifier: Modifier = Modifier,
    opaque: Boolean = false,
) {
    Column(
        modifier
            .background(if (opaque) Color.White else Color.White.copy(alpha = 0.55f))
            .statusBarsPadding()
            .padding(horizontal = 12.dp, vertical = 18.dp),
    ) {
        Row(verticalAlignment = Alignment.CenterVertically, modifier = Modifier.padding(horizontal = 6.dp)) {
            Box(
                Modifier
                    .size(38.dp)
                    .clip(RoundedCornerShape(10.dp))
                    .background(Acc.brandGradient),
                contentAlignment = Alignment.Center,
            ) {
                Text("ACC", color = Color.White, fontSize = 13.sp, fontWeight = FontWeight.Black)
            }
            Spacer(Modifier.width(10.dp))
            Column {
                Text("爱查查", fontSize = 15.sp, fontWeight = FontWeight.Bold, color = Acc.Ink)
                Text("v${BuildConfig.VERSION_NAME}（${BuildConfig.ACCBUILD_NAME}）", fontSize = 11.sp, color = Acc.Muted2)
            }
        }

        Spacer(Modifier.height(20.dp))
        tabs.forEachIndexed { i, item -> NavRow(item, i == selected) { onSelect(i) } }

        Spacer(Modifier.weight(1f))
        Divider(color = Acc.Border)
        Spacer(Modifier.height(10.dp))
        Row(verticalAlignment = Alignment.CenterVertically, modifier = Modifier.padding(horizontal = 6.dp)) {
            Box(
                Modifier
                    .size(30.dp)
                    .clip(CircleShape)
                    .background(Acc.BrandLight.copy(alpha = 0.22f)),
                contentAlignment = Alignment.Center,
            ) {
                Text(user.take(1).ifBlank { "T" }, fontSize = 13.sp, color = Acc.Brand, fontWeight = FontWeight.Bold)
            }
            Spacer(Modifier.width(8.dp))
            Column {
                Text(user.ifBlank { prefs.lastUser }, fontSize = 13.sp, color = Acc.Ink)
                Text(prefs.role.ifBlank { "管理员" }, fontSize = 11.sp, color = Acc.Muted2)
            }
        }
    }
}

@Composable
private fun NavRow(item: NavItem, active: Boolean, onClick: () -> Unit) {
    Row(
        Modifier
            .fillMaxWidth()
            .height(42.dp)
            .clip(RoundedCornerShape(11.dp))
            .background(if (active) Color.White.copy(alpha = 0.92f) else Color.Transparent)
            .clickable { onClick() }
            .padding(horizontal = 10.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Icon(item.icon, null, tint = if (active) Acc.Brand else Acc.Muted, modifier = Modifier.size(19.dp))
        Spacer(Modifier.width(10.dp))
        Text(
            item.title,
            fontSize = 14.sp,
            fontWeight = if (active) FontWeight.SemiBold else FontWeight.Normal,
            color = if (active) Acc.Ink else Acc.Muted,
        )
    }
}

/**
 * 大标题栏。embedded = true 时它被塞进列表当首项：横向内边距交给列表的 16dp，
 * 自己只保留状态栏 inset 和纵向留白，这样滚动时会整条跟着页面滑走（与 iOS ACCHeader 一致）。
 */
@Composable
private fun TopBar(title: String, subtitle: String, embedded: Boolean = false) {
    Row(
        Modifier
            .fillMaxWidth()
            .statusBarsPadding()
            .padding(
                start = if (embedded) 0.dp else 14.dp,
                end = if (embedded) 0.dp else 14.dp,
                top = if (embedded) 10.dp else 10.dp,
                bottom = if (embedded) 2.dp else 10.dp,
            ),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        // 与 iOS ACCHeader 一致：标题左侧是 ACC 渐变方块图标
        Box(
            Modifier
                .size(40.dp)
                .clip(RoundedCornerShape(12.dp))
                .background(Acc.brandGradient),
            contentAlignment = Alignment.Center,
        ) {
            Text("ACC", color = Color.White, fontSize = 12.sp, fontWeight = FontWeight.Black)
        }
        Spacer(Modifier.width(12.dp))
        Column(Modifier.weight(1f)) {
            Text(
                title,
                fontSize = 20.sp,
                fontWeight = FontWeight.Bold,
                color = Acc.Ink,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis,
            )
            Text(
                subtitle,
                fontSize = 11.5.sp,
                color = Acc.Muted2,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis,
            )
        }
    }
}

/**
 * 状态栏磨砂：标题栏改成跟页面一起上滑后，滑到一半会顶进状态栏和时间/电量叠在一起。
 * 与 iOS TopStatusScrim 同口径，只在状态栏高度铺一层「背景色→透明」的渐变盖住。
 */
@Composable
private fun StatusScrim(modifier: Modifier = Modifier) {
    val dark = com.acc.tb.data.AppTheme.dark
    val base = if (dark) Color(0xFF0C121B) else Color(0xFFF4F7FC)
    Box(
        modifier
            .fillMaxWidth()
            .windowInsetsTopHeight(WindowInsets.statusBars)
            .background(
                Brush.verticalGradient(
                    0f to base.copy(alpha = 0.95f),
                    0.7f to base.copy(alpha = 0.72f),
                    1f to base.copy(alpha = 0f),
                )
            )
    )
}

/** 模块占位：说明这一页要做到什么，并给出网页版入口 */
@Composable
private fun ModuleStub(item: NavItem, prefs: Prefs, user: String, onLogout: () -> Unit) {
    val ctx = LocalContext.current
    Column(
        Modifier
            .fillMaxSize()
            .verticalScroll(rememberScrollState())
            .padding(horizontal = 16.dp, vertical = 8.dp),
    ) {
        GlassCard(Modifier.fillMaxWidth()) {
            Column(Modifier.padding(18.dp), verticalArrangement = Arrangement.spacedBy(12.dp)) {
                Row(verticalAlignment = Alignment.CenterVertically) {
                    Icon(item.icon, null, tint = Acc.Brand, modifier = Modifier.size(20.dp))
                    Spacer(Modifier.width(8.dp))
                    Text(item.title, fontSize = 16.sp, fontWeight = FontWeight.SemiBold, color = Acc.Ink)
                    Spacer(Modifier.weight(1f))
                    Text(
                        "移植中",
                        fontSize = 11.sp,
                        color = Color(0xFF8A6A2A),
                        modifier = Modifier
                            .clip(RoundedCornerShape(8.dp))
                            .background(Color(0xFFFFF6E3))
                            .padding(horizontal = 8.dp, vertical = 3.dp),
                    )
                }
                Text(item.desc, fontSize = 13.sp, color = Acc.Muted, lineHeight = 20.sp)

                Box(
                    Modifier
                        .fillMaxWidth()
                        .height(44.dp)
                        .clip(RoundedCornerShape(12.dp))
                        .background(Acc.brandGradient)
                        .clickable {
                            ctx.startActivity(
                                Intent(Intent.ACTION_VIEW, Uri.parse(BuildConfig.SITE_BASE + "/")),
                            )
                        },
                    contentAlignment = Alignment.Center,
                ) {
                    Text("用浏览器打开网页版", color = Color.White, fontSize = 15.sp, fontWeight = FontWeight.SemiBold)
                }
            }
        }

        Spacer(Modifier.height(14.dp))
        GlassCard(Modifier.fillMaxWidth()) {
            Column(Modifier.padding(18.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
                Text("当前状态", fontSize = 14.sp, fontWeight = FontWeight.SemiBold, color = Acc.Ink)
                InfoRow("账号", user.ifBlank { prefs.lastUser })
                InfoRow("角色", prefs.role.ifBlank { "管理员" })
                InfoRow("版本", "v${BuildConfig.VERSION_NAME}（${BuildConfig.ACCBUILD_NAME}）")
                InfoRow("构建号", BuildConfig.VERSION_CODE.toString())
                Spacer(Modifier.height(4.dp))
                Text(
                    "退出登录",
                    fontSize = 14.sp,
                    color = Acc.Danger,
                    modifier = Modifier.clickable { onLogout() },
                )
            }
        }
        Spacer(Modifier.height(20.dp))
    }
}

@Composable
private fun NativeSettings(
    title: String,
    prefs: Prefs,
    user: String,
    session: WebSession,
    onLogout: () -> Unit,
) {
    var probe by remember { mutableStateOf("") }
    var busy by remember { mutableStateOf(false) }
    Column(
        Modifier
            .fillMaxSize()
            .verticalScroll(rememberScrollState())
            .padding(horizontal = 16.dp, vertical = 8.dp),
    ) {
        GlassCard(Modifier.fillMaxWidth()) {
            Column(Modifier.padding(18.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
                Text(title, fontSize = 16.sp, fontWeight = FontWeight.SemiBold, color = Acc.Ink)
                Divider(color = Acc.Border)
                InfoRow("账号", user.ifBlank { prefs.lastUser })
                InfoRow("角色", prefs.role.ifBlank { "管理员" })
                InfoRow("版本", "v${BuildConfig.VERSION_NAME}（${BuildConfig.ACCBUILD_NAME}）")
                InfoRow("构建号", BuildConfig.VERSION_CODE.toString())
                InfoRow("站点", BuildConfig.SITE_BASE)
                Spacer(Modifier.height(4.dp))
                if (title == "连接诊断") {
                    Box(
                        Modifier
                            .fillMaxWidth()
                            .height(40.dp)
                            .clip(RoundedCornerShape(11.dp))
                            .background(Acc.BrandLight.copy(alpha = 0.16f))
                            .clickable {
                                if (busy) return@clickable
                                busy = true
                                probe = "检查中…"
                                session.fetch("/api/sess", "GET", null) { st, txt ->
                                    val sid = try {
                                        val o = org.json.JSONObject(txt)
                                        if (o.optBoolean("ok")) o.optString("sid", "(空)") else "未登录"
                                    } catch (_: Exception) {
                                        "解析失败"
                                    }
                                    session.fetch("/api/ping", "GET", null) { st2, txt2 ->
                                        busy = false
                                        probe = "/api/sess → HTTP $st，会话 $sid\n/api/ping → HTTP $st2，${txt2.take(80)}"
                                    }
                                }
                            },
                        contentAlignment = Alignment.Center,
                    ) {
                        Text(
                            if (busy) "检查中…" else "运行连接自检",
                            fontSize = 14.sp,
                            fontWeight = FontWeight.SemiBold,
                            color = Acc.Brand,
                        )
                    }
                    if (probe.isNotBlank()) {
                        Text(probe, fontSize = 12.sp, color = Acc.Muted, lineHeight = 18.sp)
                    }
                }
                Text("这一页按阶段 7 与 iOS 的「设置 / 连接诊断」对齐。", fontSize = 12.sp, color = Acc.Muted2)
                Text(
                    "退出登录",
                    fontSize = 14.sp,
                    color = Acc.Danger,
                    modifier = Modifier.clickable { onLogout() },
                )
            }
        }
        Spacer(Modifier.height(20.dp))
    }
}

@Composable
private fun InfoRow(k: String, v: String) {
    Row(Modifier.fillMaxWidth()) {
        Text(k, fontSize = 13.sp, color = Acc.Muted2, modifier = Modifier.width(64.dp))
        Text(v, fontSize = 13.sp, color = Acc.Ink)
    }
}

/** 附表核查的副标题：层级 + 当前审计费折扣（对齐 iOS「省级 · 审计费折扣 86.8%」） */
private fun chkSubtitle(): String {
    val tier = if (com.acc.tb.chk.ChkCenter.region == "wuhan") "武汉市级" else "省级"
    return "$tier · 审计费折扣 ${com.acc.tb.chk.ChkCenter.disc}"
}

/** 当前 Compose 所在的 Activity（兜底回桌面用）：Context 可能是 ContextWrapper 包了几层 */
private fun Context.findActivity(): Activity? {
    var c: Context = this
    while (c is ContextWrapper) {
        if (c is Activity) return c
        c = c.baseContext
    }
    return null
}

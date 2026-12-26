package com.acc.tb.ui

import android.widget.Toast
import androidx.compose.animation.AnimatedContent
import androidx.compose.animation.core.FastOutSlowInEasing
import androidx.compose.animation.core.tween
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.slideInHorizontally
import androidx.compose.animation.slideOutHorizontally
import androidx.compose.animation.togetherWith
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.Divider
import androidx.compose.material3.LinearProgressIndicator
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.acc.tb.BuildConfig
import com.acc.tb.data.AppTheme
import com.acc.tb.data.Prefs
import com.acc.tb.net.AdminApi
import com.acc.tb.net.SettingsApi
import com.acc.tb.rep.ReportPack
import com.acc.tb.ui.admin.AdminRecordsScreen
import com.acc.tb.ui.admin.AdminUsersScreen
import com.acc.tb.ui.admin.NoticeAdminScreen
import com.acc.tb.ui.admin.PrimaryButton
import com.acc.tb.ui.admin.SiteFilesScreen
import com.acc.tb.ui.admin.TrashScreen
import com.acc.tb.web.WebSession
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import org.json.JSONObject

/**
 * 设置页（对齐 iOS SettingsView：账号 / 外观 / 站点管理 / 诊断与记录 / 关于与更新）。
 * 每一行都是「行首符号 + 标题（必要时带一行说明）+ 右侧状态/箭头」，与 iOS 的分组卡一致。
 */
@Composable
fun SettingsScreen(
    prefs: Prefs,
    user: String,
    session: WebSession,
    onLogout: () -> Unit,
    header: @Composable () -> Unit = {},
    onSubPage: (Boolean) -> Unit = {},
    onImmersive: (Boolean) -> Unit = {},
) {
    var page by remember { mutableStateOf("root") }
    // 卡片是否打开，和「当前是哪一页」分开记：
    // 关闭时先只把 sheetOpen 置 false，page 留到退场动画结束（onClosed）再复位，
    // 否则退场那 200ms 里卡片内容会瞬间换成上一个页面（亮白列表），看着就是"关的时候闪一下白"
    var sheetOpen by remember { mutableStateOf(false) }
    // 二级页现在是盖在上面的卡片（Dialog），底下的根页必须原样留着：
    // 不能再通知外层隐藏大标题/底栏，否则打开卡片时背景会整体往上一跳（用户看到的就是"整个背景往上推"）
    androidx.activity.compose.BackHandler(enabled = sheetOpen) { sheetOpen = false }

    // 卡片打开时藏底栏：卡片从底部铺上来，浮岛压在上面会挡它的底部按钮
    androidx.compose.runtime.LaunchedEffect(sheetOpen) { onImmersive(sheetOpen) }

    // 二级页推入 / 返回：根页留在原地左移压暗，二级页整页滑入
    // （全 App 统一走 PageSlide；根页不重建，返回时不丢滚动位置、不闪白）
    // 卡片高度按页面实际内容给：表单、开关这类短页面不要把整屏拉满，长列表页才占满
    val pageHeight = when {
        page == "pwd" -> 0.42f
        page == "name" -> 0.38f
        page == "sitename" -> 0.46f
        page == "security" -> 0.55f
        page == "update" -> 0.62f
        page == "about" -> 0.68f
        page == "icons" -> 0.74f
        page == "global" -> 0.78f
        page == "template" -> 0.78f
        page == "licenses" -> 0.84f
        else -> 0.94f
    }
    SheetSlide(
        open = sheetOpen,
        modifier = Modifier.fillMaxSize(),
        heightFraction = pageHeight,
        onDismiss = { sheetOpen = false },
        // 关到底不用复位 page：下次打开会重新设。少一次状态变更，窗口消失那帧就少一次整页重组（关卡片不再顿一下）
        onClosed = {},
        // 卡片上没有返回箭头了：系统返回键先逐级退回（关于→开源许可 这种），最外层才关卡片
        onBack = {
            val back = if (page == "root") "root" else backTarget(page)
            if (back != "root") {
                page = back
                true
            } else false
        },
        root = {
            SettingsRootPage(
                prefs = prefs,
                user = user,
                session = session,
                onLogout = onLogout,
                header = header,
                onOpen = { page = it; sheetOpen = true },
            )
        },
        page = {
            // 二级页之间再往下钻（关于 → 开源许可、用户管理 → 账号记录）用轻量淡入，
            // 不再整页横滑一遍，层级深了也不觉得来回晃
            SwapFade(page) { k ->
                val p = k as String
                SubPage(title = pageTitle(p)) {
                    when {
                        p == "icons" -> AppIconPage(prefs)
                        p == "global" -> GlobalSettingsPage(prefs.role == "admin", onOpen = { page = it })
                        p == "security" -> SecurityPage(prefs, user.ifBlank { prefs.lastUser })
                        p == "pwd" -> ChangePwdPage(prefs, user.ifBlank { prefs.lastUser })
                        p == "name" -> ChangeNamePage(prefs, user.ifBlank { prefs.lastUser }, prefs.role == "admin")
                        p == "admin" -> AdminUsersScreen(prefs, onOpenRecords = { page = "records" })
                        p == "records" -> AdminRecordsScreen(session)
                        p == "notice" -> NoticeAdminScreen()
                        p == "sitefiles" -> SiteFilesScreen(user.ifBlank { prefs.lastUser })
                        p == "sitename" -> SiteNamePage()
                        p == "template" -> TemplatePage(onEdit = { page = "tpl:" + it }, onNeedWeb = { page = "web:/home" })
                        p == "trash" -> TrashScreen(prefs)
                        p == "diag" -> DiagScreen()
                        p == "changelog" -> ChangelogScreen()
                        p == "oplog" -> OpLogScreen()
                        p == "board" -> BoardScreen()
                        p == "about" -> AboutPage(prefs = prefs, onLicenses = { page = "licenses" })
                        p == "licenses" -> LicensesPage()
                        p == "update" -> UpdatePage(prefs)
                        p.startsWith("web:") -> AppWebPage(p.removePrefix("web:"))
                        p.startsWith("tpl:") -> {
                            val parts = p.removePrefix("tpl:").split("|", limit = 4)
                            TemplateEditorPage(
                                kind = parts.getOrElse(0) { "chk" },
                                id = parts.getOrElse(1) { "" },
                                name = parts.getOrElse(2) { "模板" },
                                body = parts.getOrElse(3) { "" },
                            )
                        }
                        else -> Text("…", fontSize = 13.sp, color = Acc.Muted)
                    }
                }
            }
        },
    )
}


/** 层级深度：root=0，其下每层 +1（用返回链推导，保证前进/返回的方向判断正确） */
private fun pageDepth(p: String): Int {
    var n = 0
    var cur = p
    while (cur != "root" && n < 8) {
        cur = backTarget(cur)
        n++
    }
    return n
}

/** 设置根页（对齐 iOS SettingsView） */
@Composable
private fun SettingsRootPage(
    prefs: Prefs,
    user: String,
    session: WebSession,
    onLogout: () -> Unit,
    header: @Composable () -> Unit = {},
    onOpen: (String) -> Unit,
) {
    val ctx = LocalContext.current
    var showContact by remember { mutableStateOf(false) }
    var confirmLogout by remember { mutableStateOf(false) }
    var updText by remember { mutableStateOf("当前 v${BuildConfig.VERSION_NAME}（${BuildConfig.ACCBUILD_NAME}）") }
    var checking by remember { mutableStateOf(false) }
    val scope = rememberCoroutineScope()
    val isAdmin = prefs.role == "admin"
    val who = user.ifBlank { prefs.lastUser }

    Column(
        // 底栏是浮层：底部多留出让位，最后一排卡片才能滚到浮岛上方
        Modifier.fillMaxSize().verticalScroll(rememberScrollState())
            .padding(start = 16.dp, end = 16.dp, top = 16.dp, bottom = 96.dp),
        verticalArrangement = Arrangement.spacedBy(14.dp),
    ) {
        // 大标题当滚动内容首项，随页面上滑（对齐 iOS）
        header()
        // 头像卡（对齐 iOS profileCard：圆形头像 + 名字 + 角色）
        GlassCard(Modifier.fillMaxWidth(), corner = 22.dp) {
            Row(Modifier.padding(16.dp), verticalAlignment = Alignment.CenterVertically) {
                Box(
                    Modifier.size(46.dp).clip(CircleShape).background(Acc.Brand.copy(alpha = 0.16f)),
                    contentAlignment = Alignment.Center,
                ) {
                    Text(
                        who.take(1).ifEmpty { "客" },
                        fontSize = 18.sp, fontWeight = FontWeight.SemiBold, color = Acc.Brand,
                    )
                }
                Spacer(Modifier.width(12.dp))
                Column {
                    Text(who.ifEmpty { "已登录" }, fontSize = 16.sp, fontWeight = FontWeight.Medium, color = Acc.Ink)
                    Spacer(Modifier.height(3.dp))
                    Text(
                        if (isAdmin) "管理员" else "普通用户",
                        fontSize = 11.sp, color = Acc.Muted2,
                    )
                }
            }
        }

        SettingsGroup("账号") {
            SettingRow(icon = "key", title = "修改密码") { onOpen("pwd") }
            if (!isAdmin) {
                RowDivider()
                SettingRow(icon = "person", title = "修改用户名") { onOpen("name") }
            }
        }

        SettingsGroup("外观") {
            SettingRow(
                icon = "palette",
                title = "App 图标",
                trailing = {
                    Row(
                        verticalAlignment = Alignment.CenterVertically,
                        horizontalArrangement = Arrangement.spacedBy(6.dp),
                    ) {
                        // 直接放桌面上那张真图，选了什么一眼就对得上
                        Image(
                            painter = painterResource(AppIcons.art(prefs.appIcon)),
                            contentDescription = null,
                            contentScale = ContentScale.Crop,
                            modifier = Modifier.size(20.dp).clip(RoundedCornerShape(6.dp)),
                        )
                        Text(AppIcons.label(prefs.appIcon), fontSize = 12.sp, color = Acc.Muted)
                    }
                },
            ) { onOpen("icons") }
        }

        if (isAdmin) {
            SettingsGroup("站点管理") {
                SettingRow(icon = "sliders", title = "全局设置") { onOpen("global") }
                RowDivider()
                SettingRow(
                    icon = "safari",
                    title = "全局设置（网页版）",
                    sub = "公告文本、账号增删、访问记录、图标上传",
                ) { onOpen("web:/home") }
                RowDivider()
                SettingRow(
                    icon = "globe",
                    title = "网页版（完整功能）",
                    sub = "整页网页版：顶栏、模块导航、所有管理浮层都在",
                ) { onOpen("web:/") }
            }
        }

        SettingsGroup("诊断与记录") {
            SettingRow(icon = "antenna", title = "连接诊断") { onOpen("diag") }
            RowDivider()
            SettingRow(icon = "history", title = "更新日志") { onOpen("changelog") }
            RowDivider()
            SettingRow(icon = "clipboard", title = "操作日志") { onOpen("oplog") }
            RowDivider()
            SettingRow(icon = "bubble", title = "留言板", tracking = 5.sp) { onOpen("board") }
        }

        SettingsGroup("关于与更新") {
            SettingRow(
                icon = "refresh",
                title = "检查更新",
                trailing = {
                    if (checking) {
                        CircularProgressIndicator(Modifier.size(14.dp), strokeWidth = 2.dp, color = Acc.Brand)
                    } else {
                        Text(
                            updText,
                            fontSize = 12.sp, color = Acc.Muted,
                            maxLines = 1, overflow = androidx.compose.ui.text.style.TextOverflow.Ellipsis,
                            modifier = Modifier.width(150.dp),
                        )
                    }
                },
            ) {
                if (checking) return@SettingRow
                scope.launch {
                    checking = true
                    updText = "正在检查…"
                    val (r, err) = withContext(Dispatchers.IO) { Updates.fetchLatest() }
                    checking = false
                    if (r == null) {
                        updText = err
                        return@launch
                    }
                    if (Updates.isNewer(r)) {
                        updText = "可更新 v${r.display}"
                        onOpen("update")
                    } else {
                        updText = "已是最新（${r.display}）"
                    }
                }
            }
            RowDivider()
            SettingRow(icon = "contact", title = "联系作者") { showContact = true }
            RowDivider()
            SettingRow(icon = "info", title = "关\u3000\u3000于") { onOpen("about") }
        }

        // 退出登录（iOS：胶囊形玻璃条，居中红字，点了先弹确认）
        Box(
            Modifier
                .fillMaxWidth()
                .clip(RoundedCornerShape(22.dp))
                .background(Acc.CardBg)
                .border(1.dp, Acc.CardEdge, RoundedCornerShape(22.dp))
                .clickable { confirmLogout = true }
                .padding(vertical = 14.dp),
            contentAlignment = Alignment.Center,
        ) {
            Text("退出登录", fontSize = 16.sp, fontWeight = FontWeight.Medium, color = Acc.Danger)
        }
        Spacer(Modifier.height(6.dp))
    }

    if (showContact) ContactAuthorDialog(onDismiss = { showContact = false })
    if (confirmLogout) {
        AccSheetDialog(
            onDismissRequest = { confirmLogout = false },
            title = { Text("退出登录", fontSize = 17.sp, fontWeight = FontWeight.SemiBold, color = Acc.Ink) },
            text = { Text("退出后需要重新登录，确定退出？", fontSize = 13.sp, color = Acc.Muted) },
            confirmButton = {
                TextButton(onClick = { confirmLogout = false; onLogout() }) {
                    Text("退出登录", color = Acc.Danger, fontSize = 14.sp)
                }
            },
            dismissButton = {
                TextButton(onClick = { confirmLogout = false }) {
                    Text("取消", color = Acc.Muted, fontSize = 14.sp)
                }
            },
            containerColor = Acc.Surface,
        )
    }
}

/** 二级页的上一级：模板编辑器回模板列表、账号记录回用户管理，其余回设置根页 */
private fun backTarget(p: String): String = when {
    p.startsWith("tpl:") -> "template"
    p == "records" -> "admin"
    p == "licenses" -> "about"
    else -> "root"
}

private fun pageTitle(p: String): String = when {
    p.startsWith("web:") -> "网页版"
    p.startsWith("tpl:") -> p.removePrefix("tpl:").split("|").getOrNull(2) ?: "模板"
    else -> when (p) {
        "icons" -> "App 图标"
        "global" -> "全局设置"
        "security" -> "账号与安全"
        "pwd" -> "修改密码"
        "name" -> "修改用户名"
        "admin" -> "用户管理"
        "records" -> "账号记录"
        "notice" -> "公告管理"
        "sitefiles" -> "文件管理"
        "sitename" -> "站点名称"
        "template" -> "记录模板与水印"
        "trash" -> "回收站"
        "diag" -> "连接诊断"
        "changelog" -> "更新日志"
        "oplog" -> "操作日志"
        "board" -> "留言板"
        "about" -> "关于"
        "licenses" -> "开源许可"
        "update" -> "检查更新"
        else -> "设置"
    }
}

/** 二级页外壳：居中标题（卡片不再放左上角返回箭头，下滑/点遮罩即可关闭，与 iOS sheet 一致） */
@Composable
private fun SubPage(title: String, content: @Composable () -> Unit) {
    Column(Modifier.fillMaxSize()) {
        Box(
            Modifier.fillMaxWidth().statusBarsPadding().padding(horizontal = 16.dp, vertical = 12.dp),
            contentAlignment = Alignment.Center,
        ) {
            Text(
                title,
                fontSize = 16.sp, fontWeight = FontWeight.SemiBold, color = Acc.Ink,
            )
        }
        Box(Modifier.weight(1f)) { content() }
    }
}

// MARK: - 通用行 / 分组

@Composable
private fun SettingsGroup(title: String, content: @Composable ColumnScope.() -> Unit) {
    Column {
        Text(
            title,
            fontSize = 14.sp, fontWeight = FontWeight.SemiBold, color = Acc.Ink,
            modifier = Modifier.padding(start = 4.dp, bottom = 10.dp),
        )
        GlassCard(Modifier.fillMaxWidth(), corner = 22.dp) {
            Column { content() }
        }
    }
}

@Composable
private fun RowDivider() {
    Divider(color = Acc.Border, modifier = Modifier.padding(start = 52.dp).height(0.6.dp))
}

@Composable
private fun SettingRow(
    icon: String,
    title: String,
    sub: String = "",
    tracking: androidx.compose.ui.unit.TextUnit = 0.sp,
    trailing: @Composable (() -> Unit)? = null,
    onClick: () -> Unit,
) {
    Row(
        Modifier.fillMaxWidth().clickable { onClick() }.padding(horizontal = 16.dp, vertical = 13.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Box(Modifier.width(24.dp), contentAlignment = Alignment.Center) {
            AccGlyph(icon, Acc.Brand, 19.dp)
        }
        Spacer(Modifier.width(12.dp))
        Column(Modifier.weight(1f)) {
            Text(
                title,
                fontSize = 15.sp,
                color = Acc.Ink,
                letterSpacing = tracking,
            )
            if (sub.isNotEmpty()) {
                Spacer(Modifier.height(2.dp))
                Text(sub, fontSize = 11.sp, color = Acc.Muted2, lineHeight = 15.sp)
            }
        }
        Spacer(Modifier.width(8.dp))
        if (trailing != null) trailing() else AccGlyph("chevron", Acc.Muted2.copy(alpha = 0.5f), 14.dp, 1.6f)
    }
}

// MARK: - App 图标

@Composable
private fun AppIconPage(prefs: Prefs) {
    val ctx = LocalContext.current
    val items = AppIcons.items
    Column(
        Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(16.dp),
        verticalArrangement = Arrangement.spacedBy(12.dp),
    ) {
        Text(
            "点一下立即切换，回到桌面就能看到新图标。后两套是节日限定，平时也能手动用。",
            fontSize = 12.sp, color = Acc.Muted2, lineHeight = 18.sp,
        )
        // 两列网格
        items.chunked(2).forEach { rowItems ->
            Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                rowItems.forEach { it0 ->
                    val on = prefs.appIcon == it0.key
                    Column(
                        Modifier
                            .weight(1f)
                            .clip(RoundedCornerShape(18.dp))
                            .background(Acc.CardBg)
                            .border(if (on) 1.6.dp else 0.8.dp, if (on) Acc.Brand.copy(alpha = 0.55f) else Acc.CardEdge, RoundedCornerShape(18.dp))
                            .clickable {
                                if (prefs.appIcon == it0.key) return@clickable
                                AppIcons.set(ctx, prefs, it0.key)
                                Toast.makeText(ctx, "已切换到「${it0.title}」，桌面图标随后自动刷新", Toast.LENGTH_SHORT).show()
                                // 少数桌面在换别名时会把当前任务收掉：等 1 秒确认界面还在，
                                // 真掉了才补一次拉起，界面没掉就不做无谓的重启（避免闪一下）
                                val act = generateSequence<android.content.Context>(ctx) {
                                    (it as? android.content.ContextWrapper)?.baseContext
                                }.filterIsInstance<android.app.Activity>().firstOrNull()
                                android.os.Handler(android.os.Looper.getMainLooper()).postDelayed({
                                    val alive = act != null && !act.isFinishing && !act.isDestroyed &&
                                        act.hasWindowFocus()
                                    if (alive) return@postDelayed
                                    runCatching {
                                        ctx.startActivity(
                                            android.content.Intent(ctx, com.acc.tb.MainActivity::class.java)
                                                .addFlags(android.content.Intent.FLAG_ACTIVITY_NEW_TASK)
                                        )
                                    }
                                }, 1000)
                            }
                            .padding(vertical = 14.dp),
                        horizontalAlignment = Alignment.CenterHorizontally,
                    ) {
                        Box(Modifier.size(76.dp), contentAlignment = Alignment.Center) {
                            // 预览就是桌面那张真图（自适应图标画面），不再是画出来的占位
                            Image(
                                painter = painterResource(AppIcons.art(it0.key)),
                                contentDescription = it0.title,
                                contentScale = ContentScale.Crop,
                                modifier = Modifier.size(76.dp).clip(RoundedCornerShape(18.dp)),
                            )
                            if (on) {
                                Box(
                                    Modifier.align(Alignment.TopEnd).size(19.dp).clip(CircleShape).background(Acc.Brand),
                                    contentAlignment = Alignment.Center,
                                ) { AccGlyph("check", Color.White, 12.dp, 2.2f) }
                            }
                        }
                        Spacer(Modifier.height(8.dp))
                        Text(it0.title, fontSize = 15.sp, fontWeight = FontWeight.SemiBold, color = Acc.Ink)
                        Text(it0.sub, fontSize = 11.sp, color = Acc.Muted2, maxLines = 1)
                    }
                }
                if (rowItems.size == 1) Spacer(Modifier.weight(1f))
            }
        }
        Text(
            "安卓版用系统的意图别名切换图标，桌面上的名字和桌面图标都会跟着变。",
            fontSize = 11.sp, color = Acc.Muted2, lineHeight = 17.sp,
        )
    }
}

// MARK: - 全局设置（对齐 iOS GlobalSettingsView）

@Composable
private fun GlobalSettingsPage(isAdmin: Boolean, onOpen: (String) -> Unit) {
    val ctx = LocalContext.current
    var theme by remember { mutableStateOf(AppTheme.choice) }
    val prefs = remember { Prefs(ctx) }

    Column(
        Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(16.dp),
        verticalArrangement = Arrangement.spacedBy(14.dp),
    ) {
        if (!isAdmin) {
            GlassCard(Modifier.fillMaxWidth(), corner = 22.dp) {
                Column(
                    Modifier.fillMaxWidth().padding(24.dp),
                    horizontalAlignment = Alignment.CenterHorizontally,
                    verticalArrangement = Arrangement.spacedBy(8.dp),
                ) {
                    AccGlyph("lock", Acc.Muted, 28.dp)
                    Text("全局设置仅管理员可用", fontSize = 15.sp, fontWeight = FontWeight.Medium, color = Acc.Ink)
                    Text("普通账号可在设置里修改密码和用户名", fontSize = 12.sp, color = Acc.Muted2)
                }
            }
            return@Column
        }

        SettingsGroup("外观") {
            Column(Modifier.padding(14.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
                Text("主题", fontSize = 15.sp, color = Acc.Ink)
                Row(
                    Modifier.fillMaxWidth().clip(RoundedCornerShape(11.dp)).background(Acc.FieldBg).padding(3.dp),
                ) {
                    listOf(AppTheme.LIGHT to "浅色", AppTheme.DARK to "深色", AppTheme.AUTO to "跟随系统").forEach { (k, label) ->
                        val on = theme == k
                        Box(
                            Modifier
                                .weight(1f).height(34.dp)
                                .clip(RoundedCornerShape(9.dp))
                                .background(if (on) Acc.Surface else Color.Transparent)
                                .clickable {
                                    theme = k
                                    AppTheme.set(ctx, prefs, k)
                                },
                            contentAlignment = Alignment.Center,
                        ) {
                            Text(
                                label, fontSize = 13.sp,
                                fontWeight = if (on) FontWeight.SemiBold else FontWeight.Normal,
                                color = if (on) Acc.Ink else Acc.Muted,
                            )
                        }
                    }
                }
            }
        }

        SettingsGroup("管理") {
            SettingRow("key", "账号与安全") { onOpen("security") }
            RowDivider()
            SettingRow("users", "用户管理") { onOpen("admin") }
            RowDivider()
            SettingRow("megaphone", "公告管理") { onOpen("notice") }
            RowDivider()
            SettingRow("folder", "文件管理") { onOpen("sitefiles") }
            RowDivider()
            SettingRow("globe", "站点名称") { onOpen("sitename") }
            RowDivider()
            SettingRow("doc", "记录模板与水印") { onOpen("template") }
            RowDivider()
            SettingRow("trash", "回收站") { onOpen("trash") }
        }
        Text(
            "账号自助、站点名称、模板与水印、回收站、主题已原生重写；公告文本、账号增删、访问记录、图标上传仍在网页版。",
            fontSize = 11.sp, color = Acc.Muted2, lineHeight = 17.sp, modifier = Modifier.padding(horizontal = 4.dp),
        )

        GlassCard(Modifier.fillMaxWidth(), corner = 22.dp) {
            SettingRow("safari", "打开网页版全局设置") { onOpen("web:/home") }
        }
        Text(
            "网页版保留全部入口，原生没覆盖到的项在这里改。",
            fontSize = 11.sp, color = Acc.Muted2, lineHeight = 17.sp, modifier = Modifier.padding(horizontal = 4.dp),
        )
    }
}

// MARK: - 账号与安全（对齐 iOS AccountSecurityView）

@Composable
private fun SecurityPage(prefs: Prefs, who: String) {
    val ctx = LocalContext.current
    val scope = rememberCoroutineScope()
    val isAdmin = prefs.role == "admin"
    var old by remember { mutableStateOf("") }
    var neo by remember { mutableStateOf("") }
    var pwdMsg by remember { mutableStateOf("") }
    var pwdBusy by remember { mutableStateOf(false) }

    var sec by remember { mutableStateOf<SettingsApi.Sec?>(null) }
    var secErr by remember { mutableStateOf("") }
    var secMsg by remember { mutableStateOf("") }
    var secBusy by remember { mutableStateOf(false) }

    fun loadSec() {
        scope.launch {
            val (s, err) = withContext(Dispatchers.IO) { SettingsApi.loadSec() }
            if (s == null) secErr = err else sec = s
        }
    }
    remember(Unit) { loadSec(); Unit }

    Column(
        Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(16.dp),
        verticalArrangement = Arrangement.spacedBy(14.dp),
    ) {
        SettingsGroup("当前登录") {
            Column(Modifier.padding(16.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
                androidx.compose.foundation.layout.Row(Modifier.fillMaxWidth()) {
                    Text("账号", fontSize = 14.sp, color = Acc.Muted, modifier = Modifier.weight(1f))
                    Text(who.ifEmpty { "—" }, fontSize = 14.sp, color = Acc.Ink)
                }
                androidx.compose.foundation.layout.Row(Modifier.fillMaxWidth()) {
                    Text("角色", fontSize = 14.sp, color = Acc.Muted, modifier = Modifier.weight(1f))
                    Text(if (isAdmin) "管理员" else "普通用户", fontSize = 14.sp, color = Acc.Ink)
                }
            }
        }

        SettingsGroup("修改密码") {
            Column(Modifier.padding(16.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
                AccLabeledField("原密码", old, { old = it }, placeholder = "当前正在使用的密码", secret = true, labelWidth = 72)
                AccLabeledField("新密码", neo, { neo = it }, placeholder = "建议 8 位以上", secret = true, labelWidth = 72)
                if (pwdMsg.isNotEmpty()) Text(pwdMsg, fontSize = 12.sp, color = Acc.Danger, lineHeight = 18.sp)
                PrimaryButton(if (pwdBusy) "正在修改…" else "保存新密码", enabled = !pwdBusy && old.isNotEmpty() && neo.isNotEmpty()) {
                    scope.launch {
                        pwdBusy = true
                        pwdMsg = ""
                        val body = JSONObject().apply {
                            if (isAdmin) {
                                put("action", "adminpwd")
                                put("admName", who)
                                put("admPwd", old)
                                put("newPwd", neo)
                            } else {
                                put("action", "selfpwd")
                                put("name", who)
                                put("oldPwd", old)
                                put("newPwd", neo)
                            }
                        }
                        val (code, obj, err) = withContext(Dispatchers.IO) { ReportPack.request("/api/users", "POST", body) }
                        pwdBusy = false
                        when {
                            code == 200 -> {
                                if (prefs.remember) prefs.password = neo
                                old = ""
                                neo = ""
                                pwdMsg = "密码已修改"
                                Toast.makeText(ctx, "密码已修改", Toast.LENGTH_SHORT).show()
                            }
                            code == 401 -> pwdMsg = "原密码不正确"
                            code == 400 -> pwdMsg = obj?.optString("error").orEmpty().ifEmpty { "新密码不符合站点密码规则" }
                            else -> pwdMsg = err.ifEmpty { "修改失败（HTTP $code）" }
                        }
                    }
                }
                Text(
                    if (isAdmin) "管理员用当前管理员密码验证。" else "用本账号原密码验证。",
                    fontSize = 11.sp, color = Acc.Muted2, lineHeight = 17.sp,
                )
            }
        }

        if (!isAdmin) {
            SettingRow("person", "修改用户名", sub = "2～24 位，可用中英文、数字、下划线、点、横线") {
                // 复用独立页：这里只做跳转提示
            }
        }

        SettingsGroup("会话与安全策略") {
            Column(Modifier.padding(16.dp), verticalArrangement = Arrangement.spacedBy(12.dp)) {
                val s = sec
                if (s == null) {
                    if (secErr.isNotEmpty()) {
                        Text(secErr, fontSize = 12.sp, color = Acc.Danger)
                        PrimaryButton("重新读取") { loadSec() }
                    } else {
                        Box(Modifier.fillMaxWidth().height(60.dp), contentAlignment = Alignment.Center) {
                            CircularProgressIndicator(Modifier.size(18.dp), strokeWidth = 2.dp, color = Acc.Brand)
                        }
                    }
                } else {
                    ToggleRow("普通账号登录滑块验证", s.slide) { s.slide = it }
                    StepperRow("单账号记录上限", s.maxPerUser, 20, 5000, 50) { s.maxPerUser = it }
                    StepperRow("回收站保留天数", s.trashDays, 1, 365, 1) { s.trashDays = it }
                    StepperRow("密码最短位数", s.pwdMin, 4, 32, 1) { s.pwdMin = it }
                    if (secMsg.isNotEmpty()) Text(secMsg, fontSize = 12.sp, color = if (secMsg.startsWith("已")) Acc.Ok else Acc.Danger)
                    PrimaryButton(if (secBusy) "正在保存…" else "保存会话与安全策略", enabled = !secBusy) {
                        scope.launch {
                            secBusy = true
                            secMsg = ""
                            val err = withContext(Dispatchers.IO) { SettingsApi.saveSec(s) }
                            secBusy = false
                            secMsg = err ?: "已保存会话与安全策略"
                        }
                    }
                }
                Text(
                    "网页端会话按服务端规则 15 分钟滑动续期；App 端（iOS / Android）登录长期有效，只有主动退出登录或服务器重启后才失效。",
                    fontSize = 11.sp, color = Acc.Muted2, lineHeight = 17.sp,
                )
            }
        }
    }
}

// MARK: - 修改密码 / 用户名（独立页，保持原有逻辑）

@Composable
private fun ChangePwdPage(prefs: Prefs, user: String) {
    val ctx = LocalContext.current
    val scope = rememberCoroutineScope()
    var old by remember { mutableStateOf("") }
    var neo by remember { mutableStateOf("") }
    var busy by remember { mutableStateOf(false) }
    var msg by remember { mutableStateOf("") }
    val isAdmin = prefs.role == "admin"

    Column(Modifier.fillMaxSize().padding(16.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
        GlassCard(Modifier.fillMaxWidth()) {
            Column(Modifier.padding(16.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
                Text("密码", fontSize = 15.sp, fontWeight = FontWeight.SemiBold, color = Acc.Ink)
                AccLabeledField("原密码", old, { old = it }, placeholder = "当前正在使用的密码", secret = true, labelWidth = 72)
                AccLabeledField("新密码", neo, { neo = it }, placeholder = "建议 8 位以上", secret = true, labelWidth = 72)
                if (msg.isNotEmpty()) Text(msg, fontSize = 12.sp, color = Acc.Danger, lineHeight = 18.sp)
                PrimaryButton(if (busy) "正在保存…" else "保存新密码", enabled = !busy && old.isNotEmpty() && neo.isNotEmpty()) {
                    scope.launch {
                        busy = true
                        msg = ""
                        val body = JSONObject().apply {
                            if (isAdmin) {
                                put("action", "adminpwd")
                                put("admName", user)
                                put("admPwd", old)
                                put("newPwd", neo)
                            } else {
                                put("action", "selfpwd")
                                put("name", user)
                                put("oldPwd", old)
                                put("newPwd", neo)
                            }
                        }
                        val (code, obj, err) = withContext(Dispatchers.IO) { ReportPack.request("/api/users", "POST", body) }
                        busy = false
                        msg = when {
                            code == 200 -> {
                                if (prefs.remember) prefs.password = neo
                                Toast.makeText(ctx, "密码已修改", Toast.LENGTH_SHORT).show()
                                old = ""
                                neo = ""
                                "密码已修改"
                            }
                            code == 401 -> "原密码不正确"
                            code == 400 -> obj?.optString("error").orEmpty().ifEmpty { "新密码不符合站点密码规则" }
                            else -> err.ifEmpty { "修改失败（HTTP $code）" }
                        }
                    }
                }
                Text(
                    if (isAdmin) "管理员用当前管理员密码验证。" else "用本账号原密码验证。",
                    fontSize = 11.sp, color = Acc.Muted2, lineHeight = 17.sp,
                )
            }
        }
    }
}

@Composable
private fun ChangeNamePage(prefs: Prefs, user: String, isAdmin: Boolean) {
    val ctx = LocalContext.current
    val scope = rememberCoroutineScope()
    var name by remember { mutableStateOf("") }
    var pwd by remember { mutableStateOf("") }
    var busy by remember { mutableStateOf(false) }
    var msg by remember { mutableStateOf("") }

    Column(Modifier.fillMaxSize().padding(16.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
        GlassCard(Modifier.fillMaxWidth()) {
            Column(Modifier.padding(16.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
                if (isAdmin) {
                    Text("管理员账号的用户名请到「用户管理」里改。", fontSize = 13.sp, color = Acc.Muted, lineHeight = 19.sp)
                } else {
                    AccLabeledField("新用户名", name, { name = it }, placeholder = "2～24 位", labelWidth = 72)
                    AccLabeledField("当前密码", pwd, { pwd = it }, placeholder = "用于验证身份", secret = true, labelWidth = 72)
                    if (msg.isNotEmpty()) Text(msg, fontSize = 12.sp, color = Acc.Danger, lineHeight = 18.sp)
                    PrimaryButton(if (busy) "正在修改…" else "修改用户名", enabled = !busy && name.isNotEmpty() && pwd.isNotEmpty()) {
                        scope.launch {
                            busy = true
                            msg = ""
                            val body = JSONObject().apply {
                                put("action", "selfname")
                                put("name", user)
                                put("pwd", pwd)
                                put("newName", name)
                            }
                            val (code, obj, err) = withContext(Dispatchers.IO) { ReportPack.request("/api/users", "POST", body) }
                            busy = false
                            msg = when {
                                code == 200 -> {
                                    prefs.account = obj?.optString("name").orEmpty().ifEmpty { name }
                                    Toast.makeText(ctx, "用户名已修改", Toast.LENGTH_SHORT).show()
                                    name = ""
                                    pwd = ""
                                    "用户名已修改"
                                }
                                code == 401 -> "密码不正确"
                                code == 409 -> "该用户名已被占用"
                                code == 400 -> obj?.optString("error").orEmpty().ifEmpty { "参数不合法" }
                                else -> err.ifEmpty { "修改失败（HTTP $code）" }
                            }
                        }
                    }
                    Text(
                        "改完原有核查记录仍归你。",
                        fontSize = 11.sp, color = Acc.Muted2, lineHeight = 17.sp,
                    )
                }
            }
        }
    }
}

// MARK: - 站点名称（对齐 iOS SiteInfoView）

@Composable
private fun SiteNamePage() {
    val ctx = LocalContext.current
    val scope = rememberCoroutineScope()
    var site by remember { mutableStateOf<SettingsApi.Site?>(null) }
    var err by remember { mutableStateOf("") }
    var msg by remember { mutableStateOf("") }
    var busy by remember { mutableStateOf(false) }

    fun load() {
        scope.launch {
            val (s, e) = withContext(Dispatchers.IO) { SettingsApi.loadSite() }
            if (s == null) err = e else { err = ""; site = s }
        }
    }
    remember(Unit) { load(); Unit }

    Column(
        Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(16.dp),
        verticalArrangement = Arrangement.spacedBy(14.dp),
    ) {
        GlassCard(Modifier.fillMaxWidth(), corner = 22.dp) {
            Column(Modifier.padding(16.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
                Text("站点名称", fontSize = 15.sp, fontWeight = FontWeight.SemiBold, color = Acc.Ink)
                val s = site
                if (s == null) {
                    if (err.isNotEmpty()) {
                        Text(err, fontSize = 12.sp, color = Acc.Danger)
                        PrimaryButton("重新读取") { load() }
                    } else {
                        Box(Modifier.fillMaxWidth().height(60.dp), contentAlignment = Alignment.Center) {
                            CircularProgressIndicator(Modifier.size(18.dp), strokeWidth = 2.dp, color = Acc.Brand)
                        }
                    }
                } else {
                    AccLabeledField("主页名称", s.home, { s.home = it }, placeholder = "留空即显示为空", labelWidth = 80)
                    AccLabeledField("登录页名称", s.login, { s.login = it }, placeholder = "留空即显示为空", labelWidth = 80)
                    AccLabeledField("标签页名称", s.tab, { s.tab = it }, placeholder = "留空即显示为空", labelWidth = 80)
                    if (msg.isNotEmpty()) Text(msg, fontSize = 12.sp, color = if (msg.startsWith("已")) Acc.Ok else Acc.Danger)
                    PrimaryButton(if (busy) "正在保存…" else "保存", enabled = !busy) {
                        scope.launch {
                            busy = true
                            msg = ""
                            val e = withContext(Dispatchers.IO) { SettingsApi.saveSite(s) }
                            busy = false
                            msg = e ?: "站点名称已保存，重新打开页面生效"
                        }
                    }
                    Text(
                        "留空即显示空——主页/登录页标题、浏览器标签和 App 内页面标题都会跟着变。保存后重新打开页面生效。",
                        fontSize = 11.sp, color = Acc.Muted2, lineHeight = 17.sp,
                    )
                }
            }
        }
        GlassCard(Modifier.fillMaxWidth(), corner = 22.dp) {
            SettingRow("refresh", "重新加载页面") { msg = "已重新加载页面" }
        }
    }
}

// MARK: - 记录模板与水印（对齐 iOS TemplateWatermarkView）

@Composable
private fun TemplatePage(onEdit: (String) -> Unit, onNeedWeb: () -> Unit) {
    val ctx = LocalContext.current
    val scope = rememberCoroutineScope()
    var tpl by remember { mutableStateOf<SettingsApi.Tpl?>(null) }
    var err by remember { mutableStateOf("") }
    var msg by remember { mutableStateOf("") }
    var busy by remember { mutableStateOf(false) }

    fun load() {
        scope.launch {
            val (t, e) = withContext(Dispatchers.IO) { SettingsApi.loadTpl() }
            if (t == null) err = e else { err = ""; tpl = t }
        }
    }
    remember(Unit) { load(); Unit }

    fun act(action: String, extra: JSONObject.() -> Unit = {}, done: (String) -> Unit = { msg = it }) {
        scope.launch {
            val r = withContext(Dispatchers.IO) { SettingsApi.tplAction(action, extra) }
            if (r == null) msg = "操作失败" else { done("操作完成"); load() }
        }
    }

    Column(
        Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(16.dp),
        verticalArrangement = Arrangement.spacedBy(14.dp),
    ) {
        val t = tpl
        if (t == null) {
            GlassCard(Modifier.fillMaxWidth(), corner = 22.dp) {
                Column(Modifier.padding(16.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
                    if (err.isNotEmpty()) {
                        Text(err, fontSize = 12.sp, color = Acc.Danger)
                        PrimaryButton("重新读取") { load() }
                    } else {
                        Box(Modifier.fillMaxWidth().height(60.dp), contentAlignment = Alignment.Center) {
                            CircularProgressIndicator(Modifier.size(18.dp), strokeWidth = 2.dp, color = Acc.Brand)
                        }
                    }
                }
            }
            return@Column
        }

        SettingsGroup("水印") {
            Column(Modifier.padding(16.dp), verticalArrangement = Arrangement.spacedBy(12.dp)) {
                ToggleRow("导出文件带水印", t.on) { t.on = it }
                AccLabeledField("水印文字", t.text, { t.text = it }, placeholder = "AI辅助核查，仅供参考", labelWidth = 80)
                AccLabeledField("水印颜色", t.color, { t.color = it }, placeholder = "#RRGGBB", labelWidth = 80)
                StepperRow("字号", t.size, 40, 240, 10) { t.size = it }
                StepperRow("不透明度 %", t.opacity, 10, 100, 5) { t.opacity = it }
                StepperRow("角度 °", t.angle, -360, 360, 15) { t.angle = it }
                if (msg.isNotEmpty()) Text(msg, fontSize = 12.sp, color = if (msg.contains("保存") || msg.contains("已")) Acc.Ok else Acc.Danger)
                PrimaryButton(if (busy) "正在保存…" else "保存水印", enabled = !busy) {
                    scope.launch {
                        busy = true
                        msg = ""
                        val e = withContext(Dispatchers.IO) { SettingsApi.saveWatermark(t) }
                        busy = false
                        msg = e ?: "水印已保存"
                    }
                }
                Text(
                    "导出的 Word 核查记录页眉水印，附表核查与报告核对记录共用。",
                    fontSize = 11.sp, color = Acc.Muted2, lineHeight = 17.sp,
                )
            }
        }

        TemplateList(
            "附表核查模板", "chk", t,
            onEdit = { onEdit(it) },
            onAction = { a, extra, ok -> act(a, extra) { msg = ok } },
        )
        TemplateList(
            "报告核对模板", "cmp", t,
            onEdit = { onEdit(it) },
            onAction = { a, extra, ok -> act(a, extra) { msg = ok } },
        )

        GlassCard(Modifier.fillMaxWidth(), corner = 22.dp) {
            SettingRow("safari", "在网页版预览与调表头") { onNeedWeb() }
        }
        Text(
            "模板正文可以直接在 App 里改；表头字段、预览和版本对比仍在网页版。",
            fontSize = 11.sp, color = Acc.Muted2, lineHeight = 17.sp, modifier = Modifier.padding(horizontal = 4.dp),
        )
    }
}

@Composable
private fun TemplateList(
    title: String,
    kind: String,
    t: SettingsApi.Tpl,
    onEdit: (String) -> Unit,
    onAction: (String, JSONObject.() -> Unit, String) -> Unit,
) {
    val list = if (kind == "chk") t.chk else t.cmp
    val def = if (kind == "chk") t.chkDef else t.cmpDef
    SettingsGroup(title) {
        if (list.isEmpty()) {
            Text(
                "当前使用程序内置默认模板",
                fontSize = 12.sp, color = Acc.Muted2,
                modifier = Modifier.padding(16.dp),
            )
        }
        list.forEachIndexed { i, v ->
            if (i > 0) RowDivider()
            Row(
                Modifier.fillMaxWidth().clickable {
                    onEdit("$kind|${v.id}|${v.name}|${v.body.replace("\n", "\\n")}")
                }.padding(horizontal = 16.dp, vertical = 12.dp),
                verticalAlignment = Alignment.CenterVertically,
            ) {
                Box(Modifier.width(24.dp), contentAlignment = Alignment.Center) {
                    AccGlyph(if (v.id == def) "check" else "doc", if (v.id == def) Acc.Brand else Acc.Muted2, 18.dp)
                }
                Spacer(Modifier.width(12.dp))
                Column(Modifier.weight(1f)) {
                    Text(v.name, fontSize = 14.sp, color = Acc.Ink)
                    Text(tplTime(v.ts), fontSize = 11.sp, color = Acc.Muted2)
                }
                if (v.id == def) {
                    Text(
                        "默认",
                        fontSize = 11.sp, color = Acc.Brand,
                        modifier = Modifier
                            .clip(RoundedCornerShape(9.dp))
                            .background(Acc.Brand.copy(alpha = 0.12f))
                            .padding(horizontal = 6.dp, vertical = 2.dp),
                    )
                    Spacer(Modifier.width(8.dp))
                }
                // 操作小按钮（iOS 是左滑：设默认 / 删除，安卓改成长按不直观，直接给两个小键）
                if (v.id != def) {
                    Text(
                        "设默认", fontSize = 11.sp, color = Acc.Brand,
                        modifier = Modifier
                            .clip(RoundedCornerShape(9.dp))
                            .background(Acc.Brand.copy(alpha = 0.10f))
                            .clickable {
                                onAction("def", { put("kind", kind); put("id", v.id) }, "已设为默认模板")
                            }
                            .padding(horizontal = 7.dp, vertical = 3.dp),
                    )
                    Spacer(Modifier.width(6.dp))
                }
                Text(
                    "删除", fontSize = 11.sp, color = Acc.Danger,
                    modifier = Modifier
                        .clip(RoundedCornerShape(9.dp))
                        .background(Acc.Danger.copy(alpha = 0.08f))
                        .clickable {
                            onAction("del", { put("kind", kind); put("id", v.id) }, "模板已删除")
                        }
                        .padding(horizontal = 7.dp, vertical = 3.dp),
                )
            }
        }
        if (list.isNotEmpty()) {
            RowDivider()
            Row(
                Modifier.fillMaxWidth().padding(horizontal = 16.dp, vertical = 12.dp),
                horizontalArrangement = Arrangement.spacedBy(16.dp),
            ) {
                Text(
                    "恢复内置默认",
                    fontSize = 13.sp, color = Acc.Danger,
                    modifier = Modifier.clickable {
                        onAction("reset", { put("kind", kind) }, "已恢复内置默认模板")
                    },
                )
            }
        }
    }
}

private fun tplTime(ts: Double): String {
    if (ts <= 0) return ""
    val f = java.text.SimpleDateFormat("yyyy-MM-dd HH:mm", java.util.Locale.CHINA)
    return f.format(java.util.Date(ts.toLong()))
}

@Composable
private fun TemplateEditorPage(kind: String, id: String, name: String, body: String) {
    val ctx = LocalContext.current
    val scope = rememberCoroutineScope()
    var text by remember { mutableStateOf(body.replace("\\n", "\n")) }
    var busy by remember { mutableStateOf(false) }
    var msg by remember { mutableStateOf("") }
    Column(Modifier.fillMaxSize().padding(16.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
        GlassCard(Modifier.fillMaxWidth().weight(1f), corner = 18.dp) {
            Box(Modifier.padding(6.dp).fillMaxSize()) {
                AccTextArea(text, { text = it }, placeholder = "模板正文", modifier = Modifier.fillMaxSize())
            }
        }
        if (msg.isNotEmpty()) Text(msg, fontSize = 12.sp, color = if (msg.contains("已")) Acc.Ok else Acc.Danger)
        PrimaryButton(if (busy) "正在保存…" else "保存模板", enabled = !busy && text.isNotBlank()) {
            scope.launch {
                busy = true
                msg = ""
                val e = withContext(Dispatchers.IO) { SettingsApi.saveTemplate(kind, id, name, text) }
                busy = false
                msg = e ?: "模板已保存"
                if (e == null) Toast.makeText(ctx, "模板已保存", Toast.LENGTH_SHORT).show()
            }
        }
    }
}

// MARK: - 步进器 / 开关

@Composable
private fun StepperRow(label: String, value: Int, min: Int, max: Int, step: Int, onChange: (Int) -> Unit) {
    Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
        Text(label, fontSize = 14.sp, color = Acc.Ink, modifier = Modifier.weight(1f))
        Row(verticalAlignment = Alignment.CenterVertically) {
            StepBtn("−", value > min) { onChange((value - step).coerceAtLeast(min)) }
            Text(
                value.toString(),
                fontSize = 14.sp, color = Acc.Muted,
                modifier = Modifier.width(48.dp),
                textAlign = androidx.compose.ui.text.style.TextAlign.Center,
            )
            StepBtn("+", value < max) { onChange((value + step).coerceAtMost(max)) }
        }
    }
}

@Composable
private fun StepBtn(text: String, enabled: Boolean, onClick: () -> Unit) {
    Box(
        Modifier
            .size(28.dp)
            .clip(CircleShape)
            .background(if (enabled) Acc.Brand.copy(alpha = 0.12f) else Acc.Muted2.copy(alpha = 0.08f))
            .clickable { if (enabled) onClick() },
        contentAlignment = Alignment.Center,
    ) {
        Text(text, fontSize = 16.sp, color = if (enabled) Acc.Brand else Acc.Muted2)
    }
}

@Composable
private fun ToggleRow(label: String, on: Boolean, onChange: (Boolean) -> Unit) {
    Row(
        Modifier.fillMaxWidth().clickable { onChange(!on) },
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Text(label, fontSize = 14.sp, color = Acc.Ink, modifier = Modifier.weight(1f))
        Box(
            Modifier
                .width(44.dp).height(26.dp)
                .clip(RoundedCornerShape(13.dp))
                .background(if (on) Acc.Brand else Acc.Muted2.copy(alpha = 0.35f))
                .padding(3.dp),
            contentAlignment = if (on) Alignment.CenterEnd else Alignment.CenterStart,
        ) {
            Box(Modifier.size(20.dp).clip(CircleShape).background(Color.White))
        }
    }
}

// MARK: - 关于（对齐 iOS AboutView）

@Composable
private fun AboutPage(prefs: Prefs, onLicenses: () -> Unit) {
    val ctx = LocalContext.current
    Column(
        Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(16.dp),
        verticalArrangement = Arrangement.spacedBy(14.dp),
    ) {
        GlassCard(Modifier.fillMaxWidth(), corner = 22.dp) {
            Column(
                Modifier.fillMaxWidth().padding(vertical = 22.dp),
                horizontalAlignment = Alignment.CenterHorizontally,
                verticalArrangement = Arrangement.spacedBy(10.dp),
            ) {
                // 直接就是桌面图标那张图（当前选中的那套），不垫蓝底，和桌面对得上
                Image(
                    painter = painterResource(AppIcons.art(prefs.appIcon)),
                    contentDescription = "爱查查",
                    contentScale = ContentScale.Crop,
                    modifier = Modifier
                        .size(84.dp)
                        .clip(RoundedCornerShape(19.dp))
                        .border(1.dp, Acc.Border.copy(alpha = 0.7f), RoundedCornerShape(19.dp)),
                )
                Text("爱查查", fontSize = 19.sp, fontWeight = FontWeight.SemiBold, color = Acc.Ink)
                Text("电网结算审核的随身核查工具", fontSize = 12.sp, color = Acc.Muted)
            }
        }

        GlassCard(Modifier.fillMaxWidth(), corner = 22.dp) {
            Column {
                SettingRow("globe", "GitHub 仓库", sub = "github.com/Tuboboy/ACC-APP") {
                    openExternal(ctx, "https://github.com/Tuboboy/ACC-APP")
                }
                RowDivider()
                SettingRow("globe", "镜像访问（国内加速）", sub = "gh-proxy.com / github.com/Tuboboy/ACC-APP") {
                    openExternal(ctx, "https://gh-proxy.com/https://github.com/Tuboboy/ACC-APP")
                }
                RowDivider()
                SettingRow("doc", "开源许可", sub = "Kotlin · Compose · 自研 docx/xlsx") { onLicenses() }
            }
        }

        Column(
            Modifier.fillMaxWidth().padding(top = 6.dp),
            horizontalAlignment = Alignment.CenterHorizontally,
            verticalArrangement = Arrangement.spacedBy(6.dp),
        ) {
            Text(
                "Version ${BuildConfig.VERSION_NAME}（${BuildConfig.ACCBUILD_NAME}）",
                fontSize = 12.sp, color = Acc.Muted,
            )
            Text("Developed by TB", fontSize = 12.sp, color = Acc.Muted.copy(alpha = 0.75f))
            Text("© 2026 TB.ALL rights reserved", fontSize = 12.sp, color = Acc.Muted.copy(alpha = 0.75f))
        }
    }
}

@Composable
private fun LicensesPage() {
    val items = listOf(
        "Kotlin 标准库" to "Apache License 2.0",
        "Jetpack Compose / Material 3" to "Apache License 2.0",
        "AndroidX Activity / Core" to "Apache License 2.0",
        "Gradle / Android Gradle Plugin" to "Apache License 2.0",
        "docx / xlsx / zip 处理为项目内自研实现" to "本仓库自有代码",
    )
    Column(
        Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(16.dp),
        verticalArrangement = Arrangement.spacedBy(10.dp),
    ) {
        GlassCard(Modifier.fillMaxWidth(), corner = 22.dp) {
            Column(Modifier.padding(16.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
                Text(
                    "爱查查安卓版使用以下开源组件，均遵循各自的许可证。",
                    fontSize = 12.sp, color = Acc.Muted, lineHeight = 18.sp,
                )
                items.forEach { (name, lic) ->
                    Column {
                        Text(name, fontSize = 13.sp, color = Acc.Ink)
                        Text(lic, fontSize = 11.sp, color = Acc.Muted2)
                    }
                    Divider(color = Acc.Border)
                }
            }
        }
    }
}

// MARK: - 检查更新（App 内下载安装，不跳发布页）

@Composable
private fun UpdatePage(prefs: Prefs) {
    val ctx = LocalContext.current
    val scope = rememberCoroutineScope()
    var state by remember { mutableIntStateOf(0) }   // 0 空闲 1 检查 2 已是新 3 有新版本 4 下载中 5 失败
    var text by remember { mutableStateOf("") }
    var rel by remember { mutableStateOf<Updates.Release?>(null) }
    var pct by remember { mutableIntStateOf(0) }

    fun check() {
        if (state == 1 || state == 4) return
        scope.launch {
            state = 1
            text = "正在检查更新…"
            val res = withContext(Dispatchers.IO) { Updates.fetchLatest() }
            val (r, err) = res
            if (r == null) {
                state = 5
                text = err
                return@launch
            }
            rel = r
            if (Updates.isNewer(r)) {
                state = 3
                text = "发现新版本 ${r.display}"
            } else {
                state = 2
                text = "已是最新版本（${r.display}）"
            }
        }
    }
    remember(Unit) { check(); Unit }

    Column(
        Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(16.dp),
        verticalArrangement = Arrangement.spacedBy(10.dp),
    ) {
        GlassCard(Modifier.fillMaxWidth(), corner = 22.dp) {
            Column(Modifier.padding(16.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
                Text("检查更新", fontSize = 15.sp, fontWeight = FontWeight.SemiBold, color = Acc.Ink)
                Row(Modifier.fillMaxWidth()) {
                    Text("当前版本", fontSize = 12.sp, color = Acc.Muted2, modifier = Modifier.width(64.dp))
                    Text(
                        "v${BuildConfig.VERSION_NAME}（${BuildConfig.ACCBUILD_NAME}）",
                        fontSize = 12.sp, color = Acc.Ink,
                    )
                }
                if (state == 1 || state == 4) {
                    LinearProgressIndicator(
                        progress = { if (state == 4) pct / 100f else 0.35f },
                        modifier = Modifier.fillMaxWidth(),
                        color = Acc.Brand,
                    )
                }
                if (text.isNotEmpty()) Text(text, fontSize = 12.sp, color = if (state == 5) Acc.Danger else Acc.Muted, lineHeight = 18.sp)
                rel?.let { r ->
                    if (state == 3 && r.notes.isNotEmpty()) {
                        Column(verticalArrangement = Arrangement.spacedBy(4.dp)) {
                            Text("更新内容", fontSize = 12.sp, color = Acc.Muted2)
                            Text(
                                r.notes.split("\n").filter { it.isNotBlank() }.joinToString("\n") { it.trim() },
                                fontSize = 12.sp, color = Acc.Ink, lineHeight = 18.sp,
                            )
                        }
                    }
                }
                when (state) {
                    3 -> PrimaryButton("下载并安装 ${rel?.display ?: ""}") {
                        val r = rel ?: return@PrimaryButton
                        scope.launch {
                            state = 4
                            pct = 0
                            text = "正在下载安装包…"
                            val file = withContext(Dispatchers.IO) {
                                Updates.download(ctx, r) { p, msg ->
                                    pct = p
                                    text = msg
                                }
                            }
                            if (file == null) {
                                state = 5
                                return@launch
                            }
                            text = "下载完成，正在打开安装器…"
                            val err = Updates.install(ctx, file)
                            if (err != null) {
                                state = 5
                                text = err
                            } else {
                                state = 0
                                text = "已交给系统安装器，按提示完成安装。"
                            }
                        }
                    }
                    4 -> PrimaryButton("正在下载…", enabled = false) {}
                    else -> PrimaryButton(if (state == 1) "正在检查…" else "重新检查") { check() }
                }
                Text(
                    "更新在 App 内完成：下载官方安装包后交给系统安装器，不跳浏览器发布页。",
                    fontSize = 11.sp, color = Acc.Muted2, lineHeight = 17.sp,
                )
            }
        }
    }
}

/** 用系统浏览器打开站点（安卓号没有内嵌网页版视图，走浏览器最稳） */
fun openExternal(ctx: android.content.Context, url: String) {
    runCatching {
        ctx.startActivity(
            android.content.Intent(android.content.Intent.ACTION_VIEW, android.net.Uri.parse(url))
                .addFlags(android.content.Intent.FLAG_ACTIVITY_NEW_TASK)
        )
    }.onFailure {
        Toast.makeText(ctx, "没有能打开网页的应用", Toast.LENGTH_SHORT).show()
    }
}

/** 联系作者：对齐 iOS ContactAuthorSheet（涂博 / QQ / 微信 / 二维码可截面） */
@Composable
private fun ContactAuthorDialog(onDismiss: () -> Unit) {
    val ctx = LocalContext.current
    val qq = "136356939"
    val wechat = "Worker8848"
    var tab by remember { mutableStateOf("wx") }
    var copied by remember { mutableStateOf("") }
    fun copy(label: String, v: String) {
        val cm = ctx.getSystemService(android.content.Context.CLIPBOARD_SERVICE) as android.content.ClipboardManager
        cm.setPrimaryClip(android.content.ClipData.newPlainText(label, v))
        copied = label
        Toast.makeText(ctx, "已复制$label", Toast.LENGTH_SHORT).show()
    }
    AccSheetHost(onDismiss = onDismiss, grabber = true) {
        val close = sheetClose()
        Column(
            Modifier
                .fillMaxWidth()
                .padding(start = 18.dp, end = 18.dp, top = 12.dp, bottom = 16.dp),
            horizontalAlignment = Alignment.CenterHorizontally,
        ) {
            Text("涂博", fontSize = 17.sp, fontWeight = FontWeight.SemiBold, color = Acc.Ink)
            Text("爱查查 · 作者", fontSize = 12.sp, color = Acc.Muted2)
            Spacer(Modifier.height(14.dp))
            ContactRow("QQ", qq) { copy("QQ 号", qq) }
            Spacer(Modifier.height(8.dp))
            ContactRow("微信", wechat) { copy("微信号", wechat) }
            Spacer(Modifier.height(14.dp))
            QrSegTabs(tab, { tab = it }, Modifier.fillMaxWidth())
            Spacer(Modifier.height(14.dp))
            QrBox(tab, box = 236.dp, image = 202.dp)
            Spacer(Modifier.height(10.dp))
            Text("长按二维码可保存到相册，或用另一台手机扫码添加", fontSize = 12.sp, color = Acc.Muted2)
            if (copied.isNotEmpty()) {
                Spacer(Modifier.height(6.dp))
                Text("已复制" + copied, fontSize = 12.sp, color = Acc.Ok)
            }
            Spacer(Modifier.height(14.dp))
            Box(
                Modifier
                    .fillMaxWidth()
                    .height(42.dp)
                    .clip(RoundedCornerShape(13.dp))
                    .background(Acc.Muted2.copy(alpha = 0.14f))
                    .clickable { close() },
                contentAlignment = Alignment.Center,
            ) { Text("关闭", fontSize = 14.sp, color = Acc.Muted) }
        }
    }
}

@Composable
private fun ContactRow(title: String, value: String, onCopy: () -> Unit) {
    Row(
        Modifier
            .fillMaxWidth()
            .clip(RoundedCornerShape(14.dp))
            .background(Acc.FieldBg)
            .clickable { onCopy() }
            .padding(horizontal = 14.dp, vertical = 12.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Text(title, fontSize = 13.sp, color = Acc.Ink, fontWeight = FontWeight.Medium)
        Spacer(Modifier.weight(1f))
        Text(value, fontSize = 13.sp, color = Acc.Muted, fontWeight = FontWeight.Medium)
        Spacer(Modifier.width(8.dp))
        Text("复制", fontSize = 11.sp, color = Acc.Brand)
    }
}


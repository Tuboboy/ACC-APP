package com.acc.tb.ui.admin

import com.acc.tb.ui.AccSheetDialog

import android.content.ClipData
import android.content.ClipboardManager
import android.content.Context
import android.widget.Toast
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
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
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material3.Divider
import androidx.compose.material3.Icon
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Add
import androidx.compose.material.icons.filled.Refresh
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateListOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.acc.tb.BuildConfig
import com.acc.tb.data.Prefs
import com.acc.tb.net.AdminApi
import com.acc.tb.ui.Acc
import com.acc.tb.ui.AccInput
import com.acc.tb.ui.GlassCard
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import org.json.JSONArray
import org.json.JSONObject
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale
import kotlin.random.Random

// MARK: - 模型

class AdminUser(
    val uid: String = "",
    val name: String = "",
    val pwd: String = "",
    val role: String = "user",
    val temp: Boolean = false,
    val tempDur: Double = 0.0,
    val started: Boolean = false,
    val expiresAt: Double = 0.0,
    val rep: Boolean = false,
    val chk: Boolean = false,
    val cmp: Boolean = false,
    val three: Boolean = false,
    val locked: Boolean = false,
) {
    val isAdmin: Boolean get() = role == "admin"
    val isTemp: Boolean get() = temp || tempDur > 0 || expiresAt > 0
    val isExpired: Boolean get() = expiresAt > 0 && expiresAt / 1000 <= System.currentTimeMillis() / 1000.0
    val secondsLeft: Double get() = expiresAt / 1000 - System.currentTimeMillis() / 1000.0

    val perms: List<String>
        get() = buildList {
            if (chk) add("附表核查")
            if (cmp) add("报告核对")
            if (rep) add("生成报告")
            if (three) add("配套附表")
        }

    val expiryText: String
        get() {
            if (!isTemp) return "永久"
            if (expiresAt > 0) {
                if (secondsLeft <= 0) return "已到期"
                return "至 " + TempGen.deadline(expiresAt) + " · 剩 " + TempGen.leftText(secondsLeft)
            }
            return "待首次登录起算 · 有效期 " + TempGen.hoursText(tempDur / 3600_000)
        }

    val stateText: String
        get() {
            if (locked) return "已锁定"
            if (isTemp) {
                if (expiresAt <= 0) return if (started) "临时" else "待首次登录起算"
                return if (isExpired) "已到期" else "临时"
            }
            return if (started) "正常" else "未首次登录"
        }

    companion object {
        fun of(d: JSONObject) = AdminUser(
            uid = d.optString("uid"),
            name = d.optString("name"),
            pwd = d.optString("pwd"),
            role = d.optString("role", "user"),
            temp = d.optBoolean("temp"),
            tempDur = d.optDouble("tempDur", 0.0),
            started = d.optBoolean("started"),
            expiresAt = d.optDouble("expiresAt", 0.0),
            rep = d.optBoolean("rep"),
            chk = d.optBoolean("chk"),
            cmp = d.optBoolean("cmp"),
            three = d.optBoolean("three"),
            locked = d.optBoolean("locked"),
        )
    }
}

class TrashFile(
    val kind: String = "",
    val id: String = "",
    val user: String = "",
    val name: String = "",
    val size: Double = 0.0,
    val deletedAt: Double = 0.0,
    val deletedBy: String = "",
    val left: Double = 0.0,
) {
    val sizeText: String
        get() = when {
            size < 1024 -> "${size.toInt()} B"
            size < 1024 * 1024 -> String.format(Locale.US, "%.1f KB", size / 1024)
            else -> String.format(Locale.US, "%.1f MB", size / 1024 / 1024)
        }
    // 站点部分版本把 left 按毫秒下发（>1000 视为毫秒），换算成天再显示
    val daysLeft: Int get() = if (left > 1000) (left / 86_400_000.0).toInt().coerceAtLeast(0) else left.toInt()
    val leftText: String get() = if (left > 0) "剩 $daysLeft 天" else "即将清理"

    companion object {
        fun of(d: JSONObject) = TrashFile(
            kind = d.optString("kind"),
            id = d.optString("id"),
            user = d.optString("user"),
            name = d.optString("name"),
            size = d.optDouble("size", 0.0),
            deletedAt = d.optDouble("deletedAt", 0.0),
            deletedBy = d.optString("deletedBy"),
            left = d.optDouble("left", 0.0),
        )
    }
}

class TrashAccount(
    val id: String = "",
    val uid: String = "",
    val name: String = "",
    val deletedAt: Double = 0.0,
    val deletedBy: String = "",
    val left: Double = 0.0,
    val temp: Boolean = false,
) {
    // 站点部分版本把 left 按毫秒下发（>1000 视为毫秒），换算成天再显示
    val daysLeft: Int get() = if (left > 1000) (left / 86_400_000.0).toInt().coerceAtLeast(0) else left.toInt()
    val leftText: String get() = if (left > 0) "剩 $daysLeft 天" else "即将清理"

    companion object {
        fun of(d: JSONObject) = TrashAccount(
            id = d.optString("id").ifEmpty { d.optString("uid") },
            uid = d.optString("uid"),
            name = d.optString("name"),
            deletedAt = d.optDouble("deletedAt", 0.0),
            deletedBy = d.optString("deletedBy"),
            left = d.optDouble("left", 0.0),
            temp = d.optBoolean("temp"),
        )
    }
}

/** 随机账号 / 时长文案（与网页版 genTempName、genTempPwd、durTxt 一致） */
object TempGen {
    private const val UPPER = "23456789ABCDEFGHJKLMNPQRSTUVWXYZ"
    private const val LOWER = "abcdefghijkmnpqrstuvwxyz"
    private const val DIGIT = "23456789"

    fun name(taken: Set<String>, adminName: String): String {
        repeat(60) {
            val n = "TMP" + (0 until 4).map { UPPER[Random.nextInt(UPPER.length)] }.joinToString("")
            if (!n.equals(adminName, true) && taken.none { it.equals(n, true) }) return n
        }
        return "TMP" + (0 until 5).map { UPPER[Random.nextInt(UPPER.length)] }.joinToString("")
    }

    fun pwd(): String = buildString {
        repeat(2) { append(LOWER[Random.nextInt(LOWER.length)]) }
        repeat(2) { append(DIGIT[Random.nextInt(DIGIT.length)]) }
        repeat(2) { append(UPPER[Random.nextInt(UPPER.length)]) }
    }

    fun hoursText(hours: Double): String {
        if (hours < 1) return "${maxOf((hours * 60).toInt(), 1)} 分钟"
        if (hours < 24) return "${hours.toInt()} 小时"
        val d = hours / 24
        if (kotlin.math.abs(d - Math.rint(d)) < 0.01) return "${Math.rint(d).toInt()} 天"
        return String.format(Locale.US, "%.1f 天", d)
    }

    fun leftText(seconds: Double): String {
        if (seconds <= 0) return "已到期"
        val h = seconds / 3600
        if (h < 1) return "${maxOf((seconds / 60).toInt(), 1)} 分钟"
        if (h < 24) return "${h.toInt()} 小时"
        return "${(h / 24).toInt()} 天"
    }

    fun deadline(ms: Double): String =
        SimpleDateFormat("M月d日 HH:mm", Locale.CHINA).format(Date(ms.toLong()))

    fun timeText(ms: Double): String =
        if (ms <= 0) "" else SimpleDateFormat("yyyy-MM-dd HH:mm", Locale.CHINA).format(Date(ms.toLong()))
}

/** 一键复制文案（与网页版 accountCopyText 一致） */
object AccountCopy {
    fun text(name: String, uid: String, pwd: String, tempDur: Double, expiresAt: Double, loginURL: String): String {
        val lines = ArrayList<String>()
        lines.add("用户名：$name")
        if (uid.isNotEmpty()) lines.add("账号：$uid")
        lines.add("密码：$pwd")
        if (expiresAt > 0) {
            lines.add("有效期至：" + TempGen.deadline(expiresAt))
        } else if (tempDur > 0) {
            lines.add("有效期：" + TempGen.hoursText(tempDur / 3600_000) + "（自首次登录起算）")
        }
        if (tempDur > 0) lines.add("账号类型：临时账号（到期后自动清退）")
        if (loginURL.isNotEmpty()) lines.add("登录地址：$loginURL")
        return lines.joinToString("\n")
    }
}

// MARK: - 数据

class AdminStore {
    val users = mutableStateListOf<AdminUser>()
    var loading by mutableStateOf(false)
    var error by mutableStateOf("")

    fun loadUsers(): String? {
        loading = true
        error = ""
        val r = AdminApi.call("/api/users")
        loading = false
        if (!r.ok) {
            error = r.msg
            return r.msg
        }
        val arr: JSONArray = r.obj?.optJSONArray("users") ?: JSONArray()
        val list = ArrayList<AdminUser>()
        for (i in 0 until arr.length()) arr.optJSONObject(i)?.let { list.add(AdminUser.of(it)) }
        list.sortWith(compareByDescending<AdminUser> { it.isAdmin }.thenBy { it.name })
        users.clear()
        users.addAll(list)
        return null
    }

    /** 用户管理的写操作：body 里必须同时带 admName + admPwd */
    fun userAction(action: String, extra: JSONObject = JSONObject(), reload: Boolean = true): String? {
        if (!AdminApi.isVerified) return "管理员身份已失效，请重新验证"
        val body = JSONObject(extra.toString()).apply {
            put("action", action)
            put("admName", AdminApi.adminName)
            put("admPwd", AdminApi.adminPwd)
        }
        val r = AdminApi.call("/api/users", method = "POST", body = body)
        if (!r.ok) {
            error = r.msg
            return r.msg
        }
        if (reload) loadUsers()
        return null
    }

    /** 新建账号：tempHours > 0 走 addtemp，否则 add；返回 uid */
    fun addUser(
        name: String, pwd: String, chk: Boolean, cmp: Boolean, rep: Boolean, three: Boolean,
        tempHours: Double = 0.0,
    ): Pair<String?, String?> {
        val extra = JSONObject().apply {
            put("name", name)
            put("pwd", pwd)
            put("chk", chk)
            put("cmp", cmp)
            put("rep", rep)
            put("three", three)
        }
        val action = if (tempHours > 0) {
            extra.put("tempHours", tempHours)
            extra.put("tempDur", Math.round(tempHours * 3600_000))
            "addtemp"
        } else {
            "add"
        }
        if (!AdminApi.isVerified) return null to "管理员身份已失效，请重新验证"
        val body = JSONObject(extra.toString()).apply {
            put("action", action)
            put("admName", AdminApi.adminName)
            put("admPwd", AdminApi.adminPwd)
        }
        val r = AdminApi.call("/api/users", method = "POST", body = body)
        if (!r.ok) {
            error = r.msg
            return null to r.msg
        }
        loadUsers()
        val uid = r.obj?.optString("uid").orEmpty()
            .ifEmpty { r.obj?.optJSONObject("user")?.optString("uid").orEmpty() }
        return uid to null
    }
}

// MARK: - 用户管理页

@Composable
fun AdminUsersScreen(
    prefs: Prefs,
    ctx: Context = LocalContext.current,
    onOpenRecords: (() -> Unit)? = null,
) {
    val scope = rememberCoroutineScope()
    val store = remember { AdminStore() }
    var verified by remember { mutableStateOf(AdminApi.isVerified) }
    var admName by remember { mutableStateOf(prefs.adminName.ifEmpty { prefs.lastUser }) }
    var admPwd by remember { mutableStateOf(prefs.adminPwd) }
    var busy by remember { mutableStateOf(false) }
    var msg by remember { mutableStateOf("") }
    var filter by remember { mutableIntStateOf(0) }
    var sort by remember { mutableIntStateOf(0) }
    var query by remember { mutableStateOf("") }
    var showAdd by remember { mutableStateOf(false) }
    var showVerify by remember { mutableStateOf(false) }
    var detail by remember { mutableStateOf<AdminUser?>(null) }
    var prompt: Pair<String, AdminUser?> by remember { mutableStateOf("" to null) }
    var confirmDel by remember { mutableStateOf<AdminUser?>(null) }

    fun tip(t: String) = Toast.makeText(ctx, t, Toast.LENGTH_SHORT).show()

    fun reload() {
        scope.launch {
            val err = withContext(Dispatchers.IO) { store.loadUsers() }
            if (err != null) msg = err
        }
    }

    // 首帧：已记住管理口令就自动验证一次（对齐 iOS「登录时勾选记住密码会自动通过」）
    remember(Unit) {
        if (!verified && admPwd.isNotEmpty()) {
            scope.launch {
                busy = true
                val err = withContext(Dispatchers.IO) { AdminApi.verify(admName, admPwd) }
                busy = false
                if (err == null) {
                    AdminApi.remember(prefs)
                    verified = true
                    reload()
                } else {
                    msg = "自动验证没通过：$err"
                }
            }
        } else if (verified) {
            reload()
        }
        Unit
    }

    if (!verified) {
        Column(
            Modifier.fillMaxSize().padding(16.dp),
            verticalArrangement = Arrangement.spacedBy(12.dp),
        ) {
            GlassCard(Modifier.fillMaxWidth()) {
                Column(Modifier.padding(18.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
                    Text("进入用户管理", fontSize = 16.sp, fontWeight = FontWeight.Bold, color = Acc.Ink)
                    Text(
                        "用管理员密码验证一次即可管理账号。口令只存在本机，退出登录时清除。",
                        fontSize = 12.sp, color = Acc.Muted, lineHeight = 19.sp,
                    )
                    Field("管理名", admName, false) { admName = it }
                    Field("管理口令", admPwd, true) { admPwd = it }
                    if (msg.isNotEmpty()) Text(msg, fontSize = 12.sp, color = Acc.Danger)
                    PrimaryButton(if (busy) "正在验证…" else "进入用户管理", enabled = !busy) {
                        if (admName.isBlank() || admPwd.isBlank()) {
                            msg = "管理名与口令都要填"
                            return@PrimaryButton
                        }
                        scope.launch {
                            busy = true
                            msg = ""
                            val err = withContext(Dispatchers.IO) { AdminApi.verify(admName.trim(), admPwd) }
                            busy = false
                            if (err == null) {
                                AdminApi.remember(prefs)
                                verified = true
                                reload()
                            } else {
                                msg = err
                            }
                        }
                    }
                }
            }
        }
        return
    }

    val filtered = store.users.filter { u ->
        val okFilter = when (filter) {
            1 -> !u.isTemp && !u.locked
            2 -> u.isTemp && !u.isExpired && !u.locked
            3 -> u.isExpired
            4 -> u.locked
            else -> true
        }
        val okQuery = query.isBlank() ||
            u.name.contains(query, true) || u.uid.contains(query, true)
        okFilter && okQuery
    }
    val sorted = when (sort) {
        1 -> filtered.sortedBy { it.name }
        2 -> filtered.sortedBy { it.uid }
        3 -> filtered.sortedBy { if (it.expiresAt <= 0) Double.MAX_VALUE else it.expiresAt }
        else -> filtered.sortedWith(compareByDescending<AdminUser> { it.isAdmin }.thenBy { it.name })
    }

    LazyColumn(
        Modifier.fillMaxSize(),
        verticalArrangement = Arrangement.spacedBy(10.dp),
        contentPadding = androidx.compose.foundation.layout.PaddingValues(16.dp, 8.dp, 16.dp, 24.dp),
    ) {
        item {
            GlassCard(Modifier.fillMaxWidth()) {
                Column(Modifier.padding(14.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        Text("用户管理", fontSize = 16.sp, fontWeight = FontWeight.Bold, color = Acc.Ink)
                        Spacer(Modifier.weight(1f))
                        if (store.loading) {
                            CircularProgressIndicator(Modifier.size(14.dp), strokeWidth = 2.dp, color = Acc.Brand)
                            Spacer(Modifier.width(6.dp))
                        }
                        Icon(
                            Icons.Filled.Refresh, null, tint = Acc.Brand,
                            modifier = Modifier.size(18.dp).clickable { reload() },
                        )
                        Spacer(Modifier.width(12.dp))
                        Row(
                            Modifier
                                .clip(RoundedCornerShape(10.dp))
                                .background(Acc.Brand.copy(alpha = 0.10f))
                                .clickable { showAdd = true }
                                .padding(horizontal = 10.dp, vertical = 5.dp),
                            verticalAlignment = Alignment.CenterVertically,
                        ) {
                            Icon(Icons.Filled.Add, null, tint = Acc.Brand, modifier = Modifier.size(14.dp))
                            Text("新建账号", fontSize = 12.sp, color = Acc.Brand)
                        }
                    }
                    Row(horizontalArrangement = Arrangement.spacedBy(16.dp)) {
                        Stat("账号", store.users.size.toString())
                        Stat("正常", store.users.count { !it.isTemp && !it.locked }.toString())
                        Stat("临时", store.users.count { it.isTemp }.toString())
                        Stat("到期", store.users.count { it.isExpired }.toString())
                        Stat("锁定", store.users.count { it.locked }.toString())
                    }
                    if (msg.isNotEmpty()) Text(msg, fontSize = 12.sp, color = Acc.Danger, lineHeight = 18.sp)
                    AccInput(
                        query, { query = it },
                        placeholder = "搜用户名或账号",
                        modifier = Modifier.fillMaxWidth(),
                        height = 40,
                    )
                    Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                        listOf("全部", "正常", "临时", "到期", "锁定").forEachIndexed { i, t ->
                            Chip(t, i == filter) { filter = i }
                        }
                    }
                    Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                        listOf("默认排序", "按用户名", "按账号", "按到期").forEachIndexed { i, t ->
                            Text(
                                t, fontSize = 11.sp,
                                color = if (i == sort) Acc.Brand else Acc.Muted2,
                                modifier = Modifier
                                    .clip(RoundedCornerShape(8.dp))
                                    .background(if (i == sort) Acc.Brand.copy(alpha = 0.10f) else Color.Transparent)
                                    .clickable { sort = i }
                                    .padding(horizontal = 7.dp, vertical = 4.dp),
                            )
                        }
                    }
                }
            }
        }

        if (onOpenRecords != null) {
            item {
                GlassCard(Modifier.fillMaxWidth()) {
                    Row(
                        Modifier.fillMaxWidth().clickable { onOpenRecords() }.padding(14.dp),
                        verticalAlignment = Alignment.CenterVertically,
                    ) {
                        Text("查看全部账号记录", fontSize = 14.sp, color = Acc.Ink)
                        Spacer(Modifier.weight(1f))
                        Text("全部账号的登录与改密记录 ›", fontSize = 11.sp, color = Acc.Muted2)
                    }
                }
            }
        }

        items(sorted) { u ->
            GlassCard(Modifier.fillMaxWidth()) {
                Column(
                    Modifier.fillMaxWidth().clickable { detail = u }.padding(14.dp),
                    verticalArrangement = Arrangement.spacedBy(4.dp),
                ) {
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        Text(u.name, fontSize = 15.sp, fontWeight = FontWeight.SemiBold, color = Acc.Ink)
                        if (u.isAdmin) Tag("管理员", Acc.Brand)
                        Tag(u.stateText, if (u.isExpired || u.locked) Acc.Danger else Acc.Muted)
                        Spacer(Modifier.weight(1f))
                        Text("详情 ›", fontSize = 11.sp, color = Acc.Muted2)
                    }
                    Text(
                        listOf(u.uid.ifEmpty { "无账号" }, u.expiryText).joinToString(" · "),
                        fontSize = 11.sp, color = Acc.Muted2,
                    )
                    Text(
                        "权限：" + u.perms.joinToString("、").ifEmpty { "无" },
                        fontSize = 11.sp, color = Acc.Muted,
                    )
                    Spacer(Modifier.height(2.dp))
                    Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                        MiniAction("改名") { prompt = "rename" to u }
                        MiniAction("改账号") { prompt = "uid" to u }
                        MiniAction("延期") { prompt = "extend" to u }
                        MiniAction("重置密码") { prompt = "reset" to u }
                        MiniAction("权限") { prompt = "perm" to u }
                        MiniAction(if (u.locked) "解锁" else "锁定") { prompt = "lock" to u }
                        MiniAction("删除", danger = true) { confirmDel = u }
                    }
                }
            }
        }

        item { Spacer(Modifier.height(6.dp)) }
    }

    if (showAdd) {
        AddUserDialog(
            taken = store.users.map { it.name }.toSet(),
            adminName = AdminApi.adminName.ifEmpty { prefs.lastUser },
            onClose = { showAdd = false },
            onCreate = { name, pwd, chk, cmp, rep, three, hours ->
                scope.launch {
                    busy = true
                    val res = withContext(Dispatchers.IO) { store.addUser(name, pwd, chk, cmp, rep, three, hours) }
                    busy = false
                    if (res.second != null) {
                        msg = res.second!!
                        return@launch
                    }
                    tip("已新建账号 $name")
                    showAdd = false
                }
            },
        )
    }

    detail?.let { u ->
        UserDetailDialog(
            u = u,
            onClose = { detail = null },
            onCopy = {
                val txt = AccountCopy.text(u.name, u.uid, u.pwd, u.tempDur, u.expiresAt, BuildConfig.SITE_BASE)
                copyText(ctx, txt)
                tip("账号信息已复制")
            },
            onAction = { act -> detail = null; prompt = act to u },
        )
    }

    if (prompt.first.isNotEmpty()) {
        val u = prompt.second
        if (u == null) {
            prompt = "" to null
        } else {
            PromptDialog(
                kind = prompt.first,
                user = u,
                onClose = { prompt = "" to null },
                onRun = { text ->
                    scope.launch {
                        busy = true
                        val act = prompt.first
                        msg = withContext(Dispatchers.IO) {
                            when (act) {
                                "rename" -> store.userAction("rename", JSONObject().put("name", u.name).put("newName", text))
                                "uid" -> store.userAction("setuid", JSONObject().put("name", u.name).put("uid", text))
                                "extend" -> store.userAction(
                                    "setexp",
                                    JSONObject().put("name", u.name).put("tempHours", text.toDoubleOrNull() ?: 0.0),
                                )
                                "reset" -> store.userAction("reset", JSONObject().put("name", u.name).put("pwd", text))
                                "lock" -> store.userAction("setlock", JSONObject().put("name", u.name).put("locked", !u.locked))
                                "perm" -> null
                                else -> null
                            }
                        } ?: ""
                        busy = false
                        prompt = "" to null
                        if (msg.isBlank()) tip("已处理") else tip(msg)
                    }
                },
                onPerm = { chk, cmp, rep, three ->
                    scope.launch {
                        busy = true
                        msg = withContext(Dispatchers.IO) {
                            store.userAction(
                                "setperm",
                                JSONObject().put("name", u.name).put("chk", chk).put("cmp", cmp)
                                    .put("rep", rep).put("three", three),
                            )
                        } ?: ""
                        busy = false
                        prompt = "" to null
                        if (msg.isBlank()) tip("权限已更新") else tip(msg)
                    }
                },
            )
        }
    }

    confirmDel?.let { u ->
        AccSheetDialog(
            onDismissRequest = { confirmDel = null },
            title = { Text("删除账号", fontSize = 15.sp, color = Acc.Ink) },
            text = {
                Text(
                    "「${u.name}」会进入回收站，${15} 天内可恢复，之后自动清理。",
                    fontSize = 13.sp, color = Acc.Muted, lineHeight = 20.sp,
                )
            },
            confirmButton = {
                TextButton(onClick = {
                    confirmDel = null
                    scope.launch {
                        val err = withContext(Dispatchers.IO) {
                            store.userAction("delete", JSONObject().put("name", u.name).put("uid", u.uid))
                        }
                        if (err == null) tip("已删除「${u.name}」") else msg = err
                    }
                }) { Text("删除", color = Acc.Danger) }
            },
            dismissButton = { TextButton(onClick = { confirmDel = null }) { Text("取消", color = Acc.Muted) } },
        )
    }
    if (busy) Box(Modifier.fillMaxSize(), contentAlignment = Alignment.Center) {
        // 轻量进度提示，不挡操作
    }
}

// MARK: - 新建账号

@Composable
private fun AddUserDialog(
    taken: Set<String>,
    adminName: String,
    onClose: () -> Unit,
    onCreate: (String, String, Boolean, Boolean, Boolean, Boolean, Double) -> Unit,
) {
    var name by remember { mutableStateOf("") }
    var pwd by remember { mutableStateOf("") }
    var chk by remember { mutableStateOf(true) }
    var cmp by remember { mutableStateOf(true) }
    var rep by remember { mutableStateOf(true) }
    var three by remember { mutableStateOf(true) }
    var dur by remember { mutableIntStateOf(1) }        // 0:1h 1:24h 2:7d 3:30d 4:永久 5:自定义
    var custom by remember { mutableStateOf("48") }
    val durs = listOf("1 小时" to 1.0, "24 小时" to 24.0, "7 天" to 168.0, "30 天" to 720.0, "永久" to 0.0)
    val hours = when (dur) {
        in 0..3 -> durs[dur].second
        4 -> 0.0
        else -> custom.toDoubleOrNull() ?: 0.0
    }
    val valid = name.isNotBlank() && pwd.length >= 6 && pwd.any { it.isLetter() } && pwd.any { it.isDigit() }

    AccSheetDialog(
        onDismissRequest = onClose,
        title = { Text("新建账号", fontSize = 15.sp, color = Acc.Ink) },
        text = {
            Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                Row(verticalAlignment = Alignment.CenterVertically) {
                    OutlinedTextField(
                        name, { name = it }, label = { Text("用户名", fontSize = 11.sp) },
                        singleLine = true, modifier = Modifier.weight(1f),
                    )
                    Spacer(Modifier.width(6.dp))
                    MiniAction("随机") { name = TempGen.name(taken, adminName) }
                }
                Row(verticalAlignment = Alignment.CenterVertically) {
                    OutlinedTextField(
                        pwd, { pwd = it }, label = { Text("密码（≥6 位，含字母和数字）", fontSize = 11.sp) },
                        singleLine = true, modifier = Modifier.weight(1f),
                    )
                    Spacer(Modifier.width(6.dp))
                    MiniAction("随机") { pwd = TempGen.pwd() }
                }
                Text("权限", fontSize = 11.sp, color = Acc.Muted2)
                Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    PermChip("附表核查", chk) { chk = !chk }
                    PermChip("报告核对", cmp) { cmp = !cmp }
                }
                Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    PermChip("生成报告", rep) { rep = !rep }
                    PermChip("配套附表", three) { three = !three }
                }
                Text("有效期", fontSize = 11.sp, color = Acc.Muted2)
                Row(horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                    durs.forEachIndexed { i, p -> Chip(p.first, i == dur) { dur = i } }
                    Chip("自定义", dur == 5) { dur = 5 }
                }
                if (dur == 5) {
                    OutlinedTextField(
                        custom, { custom = it }, label = { Text("小时数，如 48", fontSize = 11.sp) },
                        singleLine = true, keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Number),
                        modifier = Modifier.fillMaxWidth(),
                    )
                }
                Text(
                    "临时账号从首次登录起算，到期自动清退；永久账号不设到期时间。",
                    fontSize = 11.sp, color = Acc.Muted2, lineHeight = 17.sp,
                )
            }
        },
        confirmButton = {
            TextButton(enabled = valid, onClick = { onCreate(name.trim(), pwd, chk, cmp, rep, three, hours) }) {
                Text("创建", color = if (valid) Acc.Brand else Acc.Muted2)
            }
        },
        dismissButton = { TextButton(onClick = onClose) { Text("取消", color = Acc.Muted) } },
    )
}

// MARK: - 详情 / 编辑

@Composable
private fun UserDetailDialog(
    u: AdminUser,
    onClose: () -> Unit,
    onCopy: () -> Unit,
    onAction: (String) -> Unit,
) {
    AccSheetDialog(
        onDismissRequest = onClose,
        title = { Text(u.name, fontSize = 16.sp, color = Acc.Ink) },
        text = {
            Column(verticalArrangement = Arrangement.spacedBy(6.dp)) {
                KV("账号", u.uid.ifEmpty { "—" })
                KV("角色", if (u.isAdmin) "管理员" else "普通用户")
                KV("状态", u.stateText)
                KV("有效期", u.expiryText)
                KV("密码", u.pwd.ifEmpty { "—" })
                KV("权限", u.perms.joinToString("、").ifEmpty { "无" })
                Spacer(Modifier.height(6.dp))
                Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    MiniAction("复制信息") { onCopy() }
                    MiniAction("改名") { onAction("rename") }
                    MiniAction("重置密码") { onAction("reset") }
                }
            }
        },
        confirmButton = { TextButton(onClick = onClose) { Text("关闭", color = Acc.Brand) } },
    )
}

@Composable
private fun PromptDialog(
    kind: String,
    user: AdminUser,
    onClose: () -> Unit,
    onRun: (String) -> Unit,
    onPerm: (Boolean, Boolean, Boolean, Boolean) -> Unit,
) {
    val title = when (kind) {
        "rename" -> "改用户名"
        "uid" -> "改账号"
        "extend" -> "延长有效期"
        "reset" -> "重置密码"
        "perm" -> "模块权限"
        "lock" -> if (user.locked) "解锁账号" else "锁定账号"
        else -> ""
    }
    val hint = when (kind) {
        "rename" -> "改完立即生效，核查记录与文件的归属同步更新。"
        "uid" -> "账号即登录时填写的编号（如 Y001）。"
        "extend" -> "输入小时数（从现在/首次登录重新计算）；输入 0 改为永久账号。"
        "reset" -> "改完立即生效，旧密码失效。"
        "perm" -> "勾选这个账号能用的模块；取消后进入对应页会被拦下。"
        "lock" -> "锁定后该账号无法登录，数据保留。"
        else -> ""
    }
    var text by remember { mutableStateOf("") }
    var chk by remember { mutableStateOf(user.chk) }
    var cmp by remember { mutableStateOf(user.cmp) }
    var rep by remember { mutableStateOf(user.rep) }
    var three by remember { mutableStateOf(user.three) }

    AccSheetDialog(
        onDismissRequest = onClose,
        title = { Text(title, fontSize = 15.sp, color = Acc.Ink) },
        text = {
            Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                Text(hint, fontSize = 12.sp, color = Acc.Muted, lineHeight = 18.sp)
                when (kind) {
                    "perm" -> {
                        Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                            PermChip("附表核查", chk) { chk = !chk }
                            PermChip("报告核对", cmp) { cmp = !cmp }
                        }
                        Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                            PermChip("生成报告", rep) { rep = !rep }
                            PermChip("配套附表", three) { three = !three }
                        }
                    }
                    "lock" -> Text(
                        "当前状态：" + user.stateText,
                        fontSize = 13.sp, color = Acc.Ink,
                    )
                    else -> OutlinedTextField(
                        text, { text = it },
                        label = {
                            Text(
                                when (kind) {
                                    "rename" -> "新用户名"
                                    "uid" -> "新账号（如 Y001）"
                                    "extend" -> "小时数，如 24"
                                    else -> "新密码"
                                },
                                fontSize = 11.sp,
                            )
                        },
                        singleLine = true,
                        keyboardOptions = KeyboardOptions(
                            keyboardType = if (kind == "extend") KeyboardType.Number else KeyboardType.Text,
                            imeAction = ImeAction.Done,
                        ),
                        modifier = Modifier.fillMaxWidth(),
                    )
                }
            }
        },
        confirmButton = {
            TextButton(onClick = {
                if (kind == "perm") onPerm(chk, cmp, rep, three)
                else if (kind == "lock") onRun("")
                else if (text.isNotBlank()) onRun(text.trim())
            }) {
                Text(
                    when (kind) {
                        "lock" -> if (user.locked) "解锁" else "锁定"
                        else -> "保存"
                    },
                    color = Acc.Brand,
                )
            }
        },
        dismissButton = { TextButton(onClick = onClose) { Text("取消", color = Acc.Muted) } },
    )
}

// MARK: - 回收站

@Composable
fun TrashScreen(prefs: Prefs) {
    val ctx = LocalContext.current
    val scope = rememberCoroutineScope()
    var files by remember { mutableStateOf(listOf<TrashFile>()) }
    var accounts by remember { mutableStateOf(listOf<TrashAccount>()) }
    var days by remember { mutableIntStateOf(15) }
    var tab by remember { mutableIntStateOf(0) }
    var msg by remember { mutableStateOf("") }
    var busy by remember { mutableStateOf(false) }

    fun load() {
        scope.launch {
            busy = true
            val r = withContext(Dispatchers.IO) { AdminApi.call("/api/trash") }
            busy = false
            if (!r.ok) {
                msg = r.msg
                return@launch
            }
            days = r.obj?.optInt("days", 15) ?: 15
            val fs = r.obj?.optJSONArray("items") ?: JSONArray()
            files = (0 until fs.length()).mapNotNull { fs.optJSONObject(it)?.let(TrashFile::of) }
            val as_ = r.obj?.optJSONArray("accounts") ?: JSONArray()
            accounts = (0 until as_.length()).mapNotNull { as_.optJSONObject(it)?.let(TrashAccount::of) }
        }
    }
    remember(Unit) { load(); Unit }

    fun act(action: String, kind: String, id: String, name: String) {
        scope.launch {
            val body = JSONObject().apply { put("action", action); put("kind", kind); put("id", id) }
            val r = withContext(Dispatchers.IO) { AdminApi.call("/api/trash", "POST", body) }
            if (!r.ok) {
                msg = r.msg
            } else {
                Toast.makeText(
                    ctx,
                    if (action == "restore") "已恢复「$name」" else "已彻底删除「$name」",
                    Toast.LENGTH_SHORT,
                ).show()
                load()
            }
        }
    }

    LazyColumn(
        Modifier.fillMaxSize(),
        verticalArrangement = Arrangement.spacedBy(10.dp),
        contentPadding = androidx.compose.foundation.layout.PaddingValues(16.dp, 8.dp, 16.dp, 24.dp),
    ) {
        item {
            GlassCard(Modifier.fillMaxWidth()) {
                Column(Modifier.padding(14.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        Text("回收站", fontSize = 16.sp, fontWeight = FontWeight.Bold, color = Acc.Ink)
                        Spacer(Modifier.weight(1f))
                        if (busy) CircularProgressIndicator(Modifier.size(14.dp), strokeWidth = 2.dp, color = Acc.Brand)
                        Spacer(Modifier.width(8.dp))
                        Icon(
                            Icons.Filled.Refresh, null, tint = Acc.Brand,
                            modifier = Modifier.size(18.dp).clickable { load() },
                        )
                    }
                    Text(
                        "删除的文件与账号保留 $days 天后自动清理，期间可恢复。",
                        fontSize = 12.sp, color = Acc.Muted, lineHeight = 18.sp,
                    )
                    if (msg.isNotEmpty()) Text(msg, fontSize = 12.sp, color = Acc.Danger)
                    Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                        Chip("文件 ${files.size}", tab == 0) { tab = 0 }
                        Chip("账号 ${accounts.size}", tab == 1) { tab = 1 }
                    }
                }
            }
        }
        if (tab == 0) {
            items(files) { f ->
                GlassCard(Modifier.fillMaxWidth()) {
                    Column(Modifier.padding(12.dp), verticalArrangement = Arrangement.spacedBy(4.dp)) {
                        Text(f.name.ifEmpty { "(无文件名)" }, fontSize = 14.sp, color = Acc.Ink, maxLines = 1, overflow = TextOverflow.Ellipsis)
                        Text(
                            listOf(f.user, f.sizeText, f.leftText, TempGen.timeText(f.deletedAt).let { "删于 $it" })
                                .filter { it.isNotBlank() }.joinToString(" · "),
                            fontSize = 11.sp, color = Acc.Muted2,
                        )
                        Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                            MiniAction("恢复") { act("restore", f.kind, f.id, f.name) }
                            MiniAction("彻底删除", danger = true) { act("purge", f.kind, f.id, f.name) }
                        }
                    }
                }
            }
        } else {
            items(accounts) { a ->
                GlassCard(Modifier.fillMaxWidth()) {
                    Column(Modifier.padding(12.dp), verticalArrangement = Arrangement.spacedBy(4.dp)) {
                        Text(a.name.ifEmpty { a.uid }, fontSize = 14.sp, color = Acc.Ink)
                        Text(
                            listOf(a.uid, a.leftText, TempGen.timeText(a.deletedAt).let { "删于 $it" })
                                .filter { it.isNotBlank() }.joinToString(" · "),
                            fontSize = 11.sp, color = Acc.Muted2,
                        )
                        Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                            MiniAction("恢复") { act("restore", "account", a.id, a.name) }
                            MiniAction("彻底删除", danger = true) { act("purge", "account", a.id, a.name) }
                        }
                    }
                }
            }
        }
        item { Spacer(Modifier.height(6.dp)) }
    }
}

// MARK: - 小组件

@Composable
fun Field(label: String, value: String, secret: Boolean, onChange: (String) -> Unit) {
    OutlinedTextField(
        value, onChange,
        label = { Text(label, fontSize = 11.sp) },
        singleLine = true,
        visualTransformation = if (secret) androidx.compose.ui.text.input.PasswordVisualTransformation()
        else androidx.compose.ui.text.input.VisualTransformation.None,
        modifier = Modifier.fillMaxWidth(),
    )
}

@Composable
fun PrimaryButton(title: String, enabled: Boolean = true, onClick: () -> Unit) {
    Box(
        Modifier
            .fillMaxWidth()
            .height(44.dp)
            .clip(RoundedCornerShape(12.dp))
            .then(if (enabled) Modifier.background(Acc.brandGradient) else Modifier.background(Acc.Muted2))
            .clickable { if (enabled) onClick() },
        contentAlignment = Alignment.Center,
    ) {
        Text(title, color = Color.White, fontSize = 15.sp, fontWeight = FontWeight.SemiBold)
    }
}

@Composable
fun Chip(text: String, on: Boolean, onClick: () -> Unit) {
    Text(
        text,
        fontSize = 11.sp,
        maxLines = 1,
        softWrap = false,
        color = if (on) Acc.Brand else Acc.Muted,
        modifier = Modifier
            .clip(RoundedCornerShape(9.dp))
            .background(if (on) Acc.Brand.copy(alpha = 0.12f) else Color.White.copy(alpha = 0.6f))
            .clickable { onClick() }
            .padding(horizontal = 9.dp, vertical = 5.dp),
    )
}

@Composable
private fun PermChip(text: String, on: Boolean, onClick: () -> Unit) = Chip(text, on, onClick)

@Composable
fun MiniAction(text: String, danger: Boolean = false, onClick: () -> Unit) {
    Text(
        text,
        fontSize = 11.sp,
        color = if (danger) Acc.Danger else Acc.Brand,
        modifier = Modifier
            .clip(RoundedCornerShape(8.dp))
            .background((if (danger) Acc.Danger else Acc.Brand).copy(alpha = 0.09f))
            .clickable { onClick() }
            .padding(horizontal = 8.dp, vertical = 4.dp),
    )
}

@Composable
fun Tag(text: String, color: Color) {
    Spacer(Modifier.width(6.dp))
    Text(
        text,
        fontSize = 10.sp,
        color = color,
        modifier = Modifier
            .clip(RoundedCornerShape(6.dp))
            .background(color.copy(alpha = 0.10f))
            .padding(horizontal = 6.dp, vertical = 2.dp),
    )
}

@Composable
private fun Stat(label: String, value: String) {
    Column {
        Text(value, fontSize = 15.sp, fontWeight = FontWeight.Bold, color = Acc.Ink)
        Text(label, fontSize = 10.sp, color = Acc.Muted2)
    }
}

@Composable
private fun KV(k: String, v: String) {
    Row {
        Text(k, fontSize = 12.sp, color = Acc.Muted2, modifier = Modifier.width(58.dp))
        Text(v, fontSize = 12.sp, color = Acc.Ink, lineHeight = 18.sp)
    }
}

fun copyText(ctx: Context, text: String) {
    val cm = ctx.getSystemService(Context.CLIPBOARD_SERVICE) as ClipboardManager
    cm.setPrimaryClip(ClipData.newPlainText("acc", text))
}

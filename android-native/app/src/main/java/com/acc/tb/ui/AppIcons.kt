package com.acc.tb.ui

import android.content.ComponentName
import android.content.Context
import android.content.pm.PackageManager
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import com.acc.tb.R
import com.acc.tb.data.Prefs

/**
 * App 图标（对齐 iOS 的「设置 → 外观 → App 图标」）。
 *
 * iOS 用 `setAlternateIconName` 换备用图标；安卓没有这个能力，标准做法是给每个图标
 * 建一个 activity-alias（清单里 .IconLight / .IconBrand …），同一时刻只启用一个，
 * 桌面显示的就是启用的那个别名带的图标。
 */
object AppIcons {

    class Item(
        val key: String,
        val title: String,
        val sub: String,
        val brush: Brush,
        val mark: Color,
    )

    val items = listOf(
        Item(
            "light", "液态玻璃", "浅底 + 蓝色玻璃",
            Brush.verticalGradient(listOf(Color(0xFFF7FAFF), Color(0xFFE4EDFB))), Color(0xFF2F6FED),
        ),
        Item(
            "brand", "品牌蓝", "浅蓝底 + 品牌蓝",
            Brush.verticalGradient(listOf(Color(0xFF6EA3F7), Color(0xFF2F6FED))), Color.White,
        ),
        Item(
            "soft", "深蓝·调浅", "蓝底 + 冰白玻璃",
            Brush.verticalGradient(listOf(Color(0xFF2E5FA8), Color(0xFF1B3F72))), Color.White,
        ),
        Item(
            "classic", "原版深蓝", "深蓝底 + 白色玻璃",
            Brush.verticalGradient(listOf(Color(0xFF1A4D8F), Color(0xFF0F2E58))), Color.White,
        ),
        Item(
            "xmas", "圣诞", "松绿底 + 红柄",
            Brush.verticalGradient(listOf(Color(0xFF17734F), Color(0xFF0C4630))), Color.White,
        ),
        Item(
            "cny", "羊年春节", "中国红 + 烫金",
            Brush.verticalGradient(listOf(Color(0xFFD8232A), Color(0xFFA8161D))), Color.White,
        ),
    )

    private val aliasSuffix = mapOf(
        "light" to ".IconLight",
        "brand" to ".IconBrand",
        "soft" to ".IconSoft",
        "classic" to ".IconClassic",
        "xmas" to ".IconXmas",
        "cny" to ".IconCny",
    )

    fun label(key: String): String = items.firstOrNull { it.key == key }?.title ?: "液态玻璃"

    /**
     * 这一套在桌面上真实长什么样。
     *
     * 注意用 ic_show_*（自适应画布裁掉外圈、只留桌面可见的 72/108），不要用 ic_art_*：
     * ic_art_* 是 108dp 的整张画布，直接拿去 App 内显示会比桌面上的观感小一圈。
     */
    fun art(key: String): Int = when (key) {
        "brand" -> R.drawable.ic_show_brand
        "soft" -> R.drawable.ic_show_soft
        "classic" -> R.drawable.ic_show_classic
        "xmas" -> R.drawable.ic_show_xmas
        "cny" -> R.drawable.ic_show_cny
        else -> R.drawable.ic_show_light
    }

    fun set(ctx: Context, prefs: Prefs, key: String) {
        val pick = if (aliasSuffix.containsKey(key)) key else "light"
        apply(ctx, pick)
        prefs.appIcon = pick
    }

    /**
     * 切换别名。**先启用目标、再关掉其它**：
     * 反过来做会出现一瞬间「一个桌面入口都没有」的空窗，部分桌面会把原快捷方式判成失效，
     * 于是桌面上留下坏图标 / 变成两个「爱查查」。已经是对的状态就不再重复下发，少折腾桌面。
     */
    private fun apply(ctx: Context, pick: String) {
        val pm = ctx.packageManager
        switchTo(pm, ctx, pick, PackageManager.COMPONENT_ENABLED_STATE_ENABLED)
        aliasSuffix.keys.filter { it != pick }.forEach {
            switchTo(pm, ctx, it, PackageManager.COMPONENT_ENABLED_STATE_DISABLED)
        }
    }

    private fun switchTo(pm: PackageManager, ctx: Context, key: String, want: Int) {
        val cn = ComponentName(ctx.packageName, ctx.packageName + (aliasSuffix[key] ?: ".IconLight"))
        val now = runCatching { pm.getComponentEnabledSetting(cn) }
            .getOrDefault(PackageManager.COMPONENT_ENABLED_STATE_DEFAULT)
        if (now == want) return
        // DEFAULT 且要启用（清单里本来就是启用的那套）就不用动，省一次桌面刷新
        if (now == PackageManager.COMPONENT_ENABLED_STATE_DEFAULT &&
            want == PackageManager.COMPONENT_ENABLED_STATE_ENABLED && key == "light") return
        runCatching { pm.setComponentEnabledSetting(cn, want, PackageManager.DONT_KILL_APP) }
    }

    /** 启动时按本地记录对齐一次（装了新包、清了数据也能回到用户选的那套） */
    fun boot(ctx: Context, prefs: Prefs) {
        val want = prefs.appIcon
        val pm = ctx.packageManager
        val cn = ComponentName(ctx.packageName, ctx.packageName + (aliasSuffix[want] ?: ".IconLight"))
        val state = runCatching { pm.getComponentEnabledSetting(cn) }.getOrDefault(PackageManager.COMPONENT_ENABLED_STATE_DEFAULT)
        val enabled = state == PackageManager.COMPONENT_ENABLED_STATE_ENABLED ||
            (state == PackageManager.COMPONENT_ENABLED_STATE_DEFAULT && want == "light")
        if (!enabled) apply(ctx, want)
    }
}

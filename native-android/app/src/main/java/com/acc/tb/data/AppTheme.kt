package com.acc.tb.data

import android.content.Context
import android.content.res.Configuration
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue

/**
 * 主题（对齐 iOS 全局设置里的「外观 → 主题：浅色 / 深色 / 跟随系统」）。
 *
 * `dark` 是 Compose 的可观察状态，Acc 里所有中性色都是读它的 getter，
 * 所以换主题时只要改这一个值，整棵界面就会自己重绘，不用重建 Activity。
 */
object AppTheme {
    const val LIGHT = "light"
    const val DARK = "dark"
    const val AUTO = "auto"

    /** 用户选择 */
    var choice by mutableStateOf(LIGHT)
        private set

    /** 当前实际生效的深色开关 */
    var dark by mutableStateOf(false)
        private set

    fun label(c: String): String = when (c) {
        DARK -> "深色"
        AUTO -> "跟随系统"
        else -> "浅色"
    }

    /** 按选择 + 系统设置解析出实际深浅 */
    fun resolve(ctx: Context, c: String = choice): Boolean = when (c) {
        DARK -> true
        LIGHT -> false
        else -> (ctx.resources.configuration.uiMode and Configuration.UI_MODE_NIGHT_MASK) ==
            Configuration.UI_MODE_NIGHT_YES
    }

    /** 从本地偏好恢复（Activity 起来时调一次，要在 setContent 之前） */
    fun boot(ctx: Context, prefs: Prefs) {
        choice = prefs.theme
        dark = resolve(ctx, choice)
    }

    /** 用户切换主题：落盘 + 立即生效 */
    fun set(ctx: Context, prefs: Prefs, c: String) {
        choice = c
        prefs.theme = c
        dark = resolve(ctx, c)
    }

    /** 系统深浅变了（configChanges 里有 uiMode，不会重建 Activity），重新解析一次 */
    fun onSystemChange(ctx: Context) {
        if (choice == AUTO) dark = resolve(ctx, AUTO)
    }
}

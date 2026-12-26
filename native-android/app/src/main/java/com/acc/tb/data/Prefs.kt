package com.acc.tb.data

import android.content.Context
import com.acc.tb.BuildConfig

/** 本地偏好：账号、记住密码、最近登录信息（对应 iOS 的 UserDefaults 部分） */
class Prefs(ctx: Context) {
    private val sp = ctx.getSharedPreferences("acc", Context.MODE_PRIVATE)

    var account: String
        get() = sp.getString("account", "") ?: ""
        set(v) = sp.edit().putString("account", v).apply()

    var password: String
        get() = sp.getString("pwd", "") ?: ""
        set(v) = sp.edit().putString("pwd", v).apply()

    /** 记住密码：默认不勾，只有用户在登录页主动勾选才置 true */
    var remember: Boolean
        get() = sp.getBoolean("remember", false)
        set(v) = sp.edit().putBoolean("remember", v).apply()

    var lastUser: String
        get() = sp.getString("lastUser", "") ?: ""
        set(v) = sp.edit().putString("lastUser", v).apply()

    var adminName: String
        get() = sp.getString("adminName", "") ?: ""
        set(v) = sp.edit().putString("adminName", v).apply()

    var adminPwd: String
        get() = sp.getString("adminPwd", "") ?: ""
        set(v) = sp.edit().putString("adminPwd", v).apply()

    var role: String
        get() = sp.getString("role", "") ?: ""
        set(v) = sp.edit().putString("role", v).apply()

    /** 主题：light / dark / auto（对齐 iOS 全局设置的「外观 → 主题」） */
    var theme: String
        get() = sp.getString("theme", "light") ?: "light"
        set(v) = sp.edit().putString("theme", v).apply()

    /** App 图标：light / brand / soft / classic / xmas / cny */
    var appIcon: String
        get() = sp.getString("appIcon", "light") ?: "light"
        set(v) = sp.edit().putString("appIcon", v).apply()

    val versionText: String get() = "${BuildConfig.VERSION_NAME}（${BuildConfig.ACCBUILD_NAME}）"

    // MARK: 附表核查参数（对齐 iOS ChkModel 的 @Published 参数项，跨启动保留）

    var chkRegion: String
        get() = sp.getString("chk.region", "prov") ?: "prov"
        set(v) = sp.edit().putString("chk.region", v).apply()

    var chkDisc: String
        get() = sp.getString("chk.disc", "") ?: ""
        set(v) = sp.edit().putString("chk.disc", v).apply()

    var chkMinFee: String
        get() = sp.getString("chk.minFee", "1500") ?: "1500"
        set(v) = sp.edit().putString("chk.minFee", v).apply()

    var chkAmt: String
        get() = sp.getString("chk.amt", "0.00") ?: "0.00"
        set(v) = sp.edit().putString("chk.amt", v).apply()

    var chkFee: String
        get() = sp.getString("chk.fee", "0.02") ?: "0.02"
        set(v) = sp.edit().putString("chk.fee", v).apply()

    var chkBasic: String
        get() = sp.getString("chk.basic", "0.4%") ?: "0.4%"
        set(v) = sp.edit().putString("chk.basic", v).apply()

    var chkCut: String
        get() = sp.getString("chk.cut", "6%") ?: "6%"
        set(v) = sp.edit().putString("chk.cut", v).apply()

    /** 送审金额一致性：上次粘贴的「编码 金额」清单 */
    var sendText: String
        get() = sp.getString("send.text", "") ?: ""
        set(v) = sp.edit().putString("send.text", v).apply()

    val versionText0: String get() = versionText


    /**
     * 退出登录：只清管理员口令。
     * 勾了「记住密码」就把账号密码留着——回登录页直接回填、点一下就能登；
     * 没勾（也就没存过密码）才顺手把 pwd 一起清掉。
     */
    fun clearLogin() {
        val e = sp.edit().remove("adminName").remove("adminPwd")
        if (!remember) e.remove("pwd")
        e.apply()
    }
}

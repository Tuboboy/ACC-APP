package com.acc.tb.web

/**
 * 本次运行内的登录凭据（只存在内存里，进程结束即丢）。
 *
 * 为什么要它：站点是 15 分钟滑动过期，客户端一旦不在 15 分钟内请求就会掉线，
 * 隐藏 WebView 被踢回登录页后 `__srcList` / `loadHist` 这些桥接函数一起消失，
 * 表现就是「查看问题清单点了没反应」「一键生成报告说未连接账号服务器」。
 * 而「记住密码」没勾时 prefs 里没有密码，冷启动之后没法自动重登；
 * 这里在内存里留一份，让同一次运行内掉线可以自动补登，同时不落盘、不违背「不保存密码」。
 */
object SessionVault {
    var name: String = ""
    var pwd: String = ""

    fun remember(name: String, pwd: String) {
        this.name = name
        this.pwd = pwd
    }

    fun clear() {
        name = ""
        pwd = ""
    }

    /** 补登用的账号：优先本次运行登录的，其次上次登录的用户名 */
    fun userOr(fallback: String): String = name.ifBlank { fallback }

    /** 补登用的密码：优先本次运行输入的，其次「记住密码」存下的 */
    fun pwdOr(fallback: String): String = pwd.ifBlank { fallback }
}

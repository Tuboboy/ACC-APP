package com.acc.tb

import android.content.res.Configuration
import android.os.Bundle
import android.util.Log
import android.widget.Toast
import android.view.ViewGroup
import android.webkit.WebView
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.size
import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.Crossfade
import androidx.compose.animation.core.tween
import androidx.compose.animation.fadeOut
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.unit.dp
import androidx.compose.ui.viewinterop.AndroidView
import com.acc.tb.chk.ChkCli
import com.acc.tb.chk.ChkEngine
import com.acc.tb.data.AppTheme
import com.acc.tb.data.Prefs
import com.acc.tb.ui.AccTheme
import com.acc.tb.ui.AppIcons
import com.acc.tb.ui.LoginScreen
import com.acc.tb.ui.RootScreen
import com.acc.tb.ui.SplashView
import com.acc.tb.web.SessionVault
import com.acc.tb.web.WebSession
import org.json.JSONObject
import kotlinx.coroutines.delay
import kotlinx.coroutines.withContext
import java.io.File

class MainActivity : ComponentActivity() {
    private lateinit var session: WebSession
    private lateinit var prefs: Prefs

    /** 补登进行中：避免自动补登 / 探活 / 桥接失联三处同时打登录接口 */
    @Volatile
    private var recovering = false

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        enableEdgeToEdge()
        val demo = BuildConfig.DEBUG && intent.getBooleanExtra("demo", false)
        prefs = Prefs(this)
        session = WebSession(this)
        // 主题与图标都要在 setContent 之前定好，否则首帧会先闪一次浅色
        AppTheme.boot(this, prefs)
        runCatching { AppIcons.boot(this, prefs) }

        // 仅 DEBUG：把附表放进 filesDir 后用 --es chkfile <文件名> 启动，跑一遍引擎自检
        // 管理接口 401 时用网页会话重取 sid（网页重登会换会话）
        com.acc.tb.net.AdminApi.sidRefresh = {
            val latch = java.util.concurrent.CountDownLatch(1)
            val got = java.util.concurrent.atomic.AtomicReference("")
            runOnUiThread {
                try {
                    session.fetchSid { s ->
                        got.set(s)
                        latch.countDown()
                    }
                } catch (e: Exception) {
                    latch.countDown()
                }
            }
            latch.await(3, java.util.concurrent.TimeUnit.SECONDS)
            got.get()
        }
        if (BuildConfig.DEBUG) {
            intent.getStringExtra("chkfile")?.let { name ->
                Thread {
                    try {
                        val f = File(filesDir, name)
                        val t0 = System.currentTimeMillis()
                        val r = ChkEngine().load(f.name, f.readBytes())
                        val txt = ChkCli.render(r)
                        File(filesDir, "chk-result.txt").writeText(txt)
                        val ms = System.currentTimeMillis() - t0
                        Log.i("ACC_CHK", "done ${ms}ms lines=${txt.lines().size}")
                        Log.i("ACC_CHK", txt.lines().getOrNull(1) ?: "")
                    } catch (e: Exception) {
                        Log.e("ACC_CHK", "fail", e)
                    }
                }.start()
            }
        }

        if (BuildConfig.DEBUG) {
            intent?.getStringExtra("updateFeed")?.takeIf { it.isNotEmpty() }?.let {
                com.acc.tb.ui.Updates.debugFeed = it
            }
        }
        setContent {
            AccTheme {
                var loggedIn by remember { mutableStateOf(demo || (prefs.lastUser.isNotBlank() && prefs.password.isNotBlank())) }
                var user by remember { mutableStateOf(if (demo) "TB" else prefs.lastUser) }

                // 会话补登：站点是 15 分钟滑动过期，掉线后隐藏网页会回到登录页，
                // 桥接函数（__srcList / loadHist）随之消失 → 表现为「点了没反应 / 未连接账号服务器」。
                // 这里用内存里的凭据自动补登一次（不依赖「记住密码」是否勾选）。
                val relogin: () -> Unit = {
                    val name0 = SessionVault.userOr(prefs.lastUser.ifBlank { prefs.account })
                    val pwd0 = SessionVault.pwdOr(prefs.password)
                    if (!recovering && name0.isNotBlank() && pwd0.isNotBlank()) {
                        recovering = true
                        Log.i("ACCWEB", "会话失联，自动补登 $name0")
                        session.login(name0, pwd0, force = false) { st, body ->
                            recovering = false
                            if (st == 200 || st == 201) {
                                val nm = body.optString("name", name0)
                                user = nm
                                SessionVault.remember(nm, pwd0)
                                com.acc.tb.net.AdminApi.configure(nm, pwd0)
                                body.optString("sid").takeIf { it.isNotEmpty() }
                                    ?.let { com.acc.tb.rep.ReportPack.sid = it }
                                session.loadPath("/home")
                                session.fetchSid { s2 -> if (s2.isNotEmpty()) com.acc.tb.rep.ReportPack.sid = s2 }
                                com.acc.tb.chk.ChkCenter.attach(this@MainActivity, prefs, session)
                                com.acc.tb.chk.ChkCenter.loadHistory()
                                // 登录成功就预取联系作者 / 联系管理员的二维码，弹层打开即出图
                                com.acc.tb.net.QrLoader.prefetch(this@MainActivity)
                            } else {
                                // 密码真的不对了（改过密码 / 账号被停用）才回登录页
                                loggedIn = false
                                session.loadPath("/login")
                                Toast.makeText(this@MainActivity, "登录状态已过期，请重新登录", Toast.LENGTH_LONG).show()
                            }
                        }
                    } else {
                        // 手里没有任何凭据（demo、清过数据）就什么都不做：
                        // 为了偶发一次桥接没取到就把人踢回登录页，比不补救更糟
                        Log.i("ACCWEB", "会话失联但没有可用凭据，跳过自动补登")
                    }
                }

                DisposableEffect(Unit) {
                    session.onSessionLost = { runOnUiThread { relogin() } }
                    onDispose { session.onSessionLost = null }
                }

                // 会话保活：每 3 分钟探一次 /api/sess，把 15 分钟滑动过期一直往后推；
                // 顺便一旦发现失效就立刻补登，别等用户点了才发现掉线。
                val probing = remember { java.util.concurrent.atomic.AtomicBoolean(false) }
                LaunchedEffect(loggedIn) {
                    if (!loggedIn) return@LaunchedEffect
                    while (true) {
                        delay(3 * 60_000L)
                        if (probing.compareAndSet(false, true)) {
                            session.touch { alive ->
                                probing.set(false)
                                if (!alive) relogin()
                            }
                        }
                    }
                }

                // 冷启动就把二维码取好（/api/qr/file 不需要登录，服务端现场生成要 1~5 秒，
                // 趁用户在登录页输入账号的时间先热身，点开弹层即出图）
                LaunchedEffect(Unit) {
                    withContext(kotlinx.coroutines.Dispatchers.IO) {
                        com.acc.tb.net.QrLoader.prefetch(applicationContext)
                    }
                }

                // 冷启动：先停在品牌启动页，等常驻 WebView 把站点首页拉起来再淡出
                // （对齐 iOS phase=probing/loading 期间显示 SplashView）
                var booting by remember { mutableStateOf(true) }
                LaunchedEffect(Unit) {
                    val t0 = System.currentTimeMillis()
                    while (!session.ready && System.currentTimeMillis() - t0 < 2500) delay(50)
                    val spent = System.currentTimeMillis() - t0
                    if (spent < 620) delay(620 - spent)
                    booting = false
                }

                Box(Modifier.fillMaxSize()) {
                    // 常驻隐藏 WebView：只在站点同源页面里发请求，Cookie 与网页一致
                    AndroidView(
                        factory = { ctx ->
                            val w = session.create()
                            (w.parent as? ViewGroup)?.removeView(w)
                            w
                        },
                        modifier = Modifier.size(1.dp),
                    )

                    // 与 iOS AppModel 一致：已登录时先静默重登（Cookie 会过期），再落到 /home
                    LaunchedEffect(loggedIn) {
                        if (!loggedIn) return@LaunchedEffect
                        while (session.web == null) delay(100)
                        // 等首屏真正 load 完成再发 login，否则 fetch 跑在 about:blank 上会失败
                        var waited = 0
                        while (!session.ready && waited < 200) { delay(150); waited++ }
                        Log.i("ACCWEB", "ready=${session.ready} url=${session.web?.url}")
                        val name = prefs.lastUser.ifBlank { prefs.account }
                        val pwd = prefs.password
                        if (name.isBlank() || pwd.isBlank()) {
                            session.loadPath("/home")
                            return@LaunchedEffect
                        }
                        session.login(name, pwd, force = false) { st, body ->
                            Log.i("ACCWEB", "relogin st=$st body=$body")
                            if (st == 200) {
                                user = body.optString("name", name)
                                SessionVault.remember(body.optString("name", name), pwd)
                                com.acc.tb.net.AdminApi.configure(body.optString("name", name), pwd)
                                val sid0 = body.optString("sid")
                                if (sid0.isNotEmpty()) com.acc.tb.rep.ReportPack.sid = sid0
                                session.loadPath("/home")
                                session.fetchSid { s2 -> if (s2.isNotEmpty()) com.acc.tb.rep.ReportPack.sid = s2 }
                                com.acc.tb.chk.ChkCenter.attach(this@MainActivity, prefs, session)
                                com.acc.tb.chk.ChkCenter.loadHistory()
                                // 登录成功就预取联系作者 / 联系管理员的二维码，弹层打开即出图
                                com.acc.tb.net.QrLoader.prefetch(this@MainActivity)
                            } else {
                                session.loadPath("/login")
                            }
                        }
                    }

                    // 登录页 ↔ 业务页：淡入淡出，与 iOS 的 transition(.opacity) 一致
                    Crossfade(targetState = loggedIn, animationSpec = tween(220), label = "auth") { on ->
                        if (on) {
                            RootScreen(
                                prefs = prefs,
                                user = user,
                                session = session,
                                onLogout = {
                                    SessionVault.clear()
                                    prefs.clearLogin()
                                    prefs.lastUser = ""
                                    user = ""
                                    loggedIn = false
                                    session.loadPath("/login")
                                },
                            )
                        } else {
                            LoginScreen(session = session, prefs = prefs) { body: JSONObject ->
                                user = body.optString("name", prefs.account)
                                SessionVault.remember(user, SessionVault.pwdOr(prefs.password))
                                com.acc.tb.net.AdminApi.configure(user, prefs.password)
                                val sid1 = body.optString("sid")
                                if (sid1.isNotEmpty()) com.acc.tb.rep.ReportPack.sid = sid1
                                loggedIn = true
                                session.loadPath("/home")
                                session.fetchSid { s3 -> if (s3.isNotEmpty()) com.acc.tb.rep.ReportPack.sid = s3 }
                                com.acc.tb.chk.ChkCenter.attach(this@MainActivity, prefs, session)
                                com.acc.tb.chk.ChkCenter.loadHistory()
                                // 登录成功就预取联系作者 / 联系管理员的二维码，弹层打开即出图
                                com.acc.tb.net.QrLoader.prefetch(this@MainActivity)
                            }
                        }
                    }

                    // 启动页盖在最上层，淡出时露出已经就绪的界面
                    AnimatedVisibility(visible = booting, exit = fadeOut(tween(450))) {
                        SplashView()
                    }
                }
            }
        }
    }

    override fun onConfigurationChanged(newConfig: Configuration) {
        super.onConfigurationChanged(newConfig)
        // 跟随系统时，深浅切换不重建 Activity，直接驱动整棵树重绘
        AppTheme.onSystemChange(this)
    }

    override fun onDestroy() {
        session.destroy()
        super.onDestroy()
    }
}

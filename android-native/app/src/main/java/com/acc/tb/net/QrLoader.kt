package com.acc.tb.net

import android.content.Context
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.webkit.CookieManager
import com.acc.tb.BuildConfig
import java.io.File
import java.net.HttpURLConnection
import java.net.URL
import java.util.concurrent.Executors

/**
 * 二维码取图（/api/qr/file?k=wx|qq，需要登录 Cookie）。
 *
 * 加载策略（v1.0.0-build31 起）：
 *  1) 内存：同一个 key 只解一次码，切 tab 立刻出图；
 *  2) 磁盘：filesDir/qr_<k>.png，下次开弹层不用等网络；
 *  3) 登录成功就后台把 wx / qq 两张一起预取，用户点开「联系作者」时基本已经就位；
 *  4) 同一 key 并发请求用 per-key 锁排队，后来者等前者结果，不再返回 null 让 UI 一直转圈。
 */
object QrLoader {
    private val mem = HashMap<String, Bitmap>()
    private val locks = HashMap<String, Any>()
    private val failed = HashSet<String>()
    private val io = Executors.newFixedThreadPool(2) { r ->
        Thread(r, "qr-io").apply { isDaemon = true }
    }

    private fun diskFile(ctx: Context, k: String) = File(ctx.filesDir, "qr_$k.png")

    fun urlFor(k: String): String =
        BuildConfig.SITE_BASE + "/api/qr/file?k=" + k + "&t=" + (System.currentTimeMillis() / 60000)

    fun cached(k: String): Bitmap? = synchronized(mem) { mem[k] }

    /** 上一次拉取是否明确失败（登录态失效 / 服务端没图），用于给 UI 一句人话而不是一直转圈 */
    fun failed(k: String): Boolean = synchronized(mem) { k in failed }

    private fun lockFor(k: String): Any = synchronized(locks) { locks.getOrPut(k) { Any() } }

    /** 内存 → 磁盘（命中就立刻可用） */
    fun quick(ctx: Context, k: String): Bitmap? {
        synchronized(mem) { mem[k] }?.let { return it }
        val f = diskFile(ctx, k)
        if (!f.exists() || f.length() <= 0L) return null
        return runCatching {
            BitmapFactory.decodeFile(f.absolutePath)?.also { b ->
                synchronized(mem) { mem[k] = b }
            }
        }.getOrNull()
    }

    /** 阻塞取图：quick 命中就直接用，否则走网络并落盘。失败返回 null（并发同 key 会等前者）。 */
    fun loadBlocking(ctx: Context, k: String): Bitmap? {
        quick(ctx, k)?.let { return it }
        val lock = lockFor(k)
        synchronized(lock) {
            // 等锁期间别的线程可能已经下好了
            quick(ctx, k)?.let { return it }
            val b = fetch(k)
            if (b == null) {
                synchronized(mem) { failed.add(k) }
                return null
            }
            synchronized(mem) {
                mem[k] = b
                failed.remove(k)
            }
            runCatching {
                diskFile(ctx, k).outputStream().use { o ->
                    b.compress(Bitmap.CompressFormat.PNG, 100, o)
                }
            }
            return b
        }
    }

    /** 登录成功 / 打开弹层时把微信 / QQ 两张一起预取，切 tab 不用再等 */
    fun prefetch(ctx: Context, keys: List<String> = listOf("wx", "qq")) {
        val app = ctx.applicationContext
        for (k in keys) {
            if (quick(ctx, k) != null) continue
            io.execute { runCatching { loadBlocking(app, k) } }
        }
    }

    /** 丢掉内存与磁盘缓存，下次重新拉（管理员换了二维码时用得上） */
    fun clear(ctx: Context) {
        synchronized(mem) {
            mem.clear()
            failed.clear()
        }
        for (k in listOf("wx", "qq")) runCatching { diskFile(ctx, k).delete() }
    }

    private fun fetch(k: String): Bitmap? {
        val url = urlFor(k)
        val conn = URL(url).openConnection() as HttpURLConnection
        conn.connectTimeout = 6000
        conn.readTimeout = 8000
        conn.instanceFollowRedirects = true
        val ck = CookieManager.getInstance().getCookie(BuildConfig.SITE_BASE)
        if (!ck.isNullOrEmpty()) conn.setRequestProperty("Cookie", ck)
        val sid = com.acc.tb.rep.ReportPack.sid
        if (sid.isNotEmpty()) conn.setRequestProperty("X-Sid", sid)
        conn.setRequestProperty(
            "User-Agent",
            "Mozilla/5.0 (Linux; Android 14) AppleWebKit/537.36 (KHTML, like Gecko) Mobile Safari/537.36 ACCAndroid",
        )
        return try {
            if (conn.responseCode !in 200..299) return null
            val bytes = conn.inputStream.use { it.readBytes() }
            if (bytes.isEmpty()) return null
            decode(bytes)
        } catch (_: Exception) {
            null
        } finally {
            runCatching { conn.disconnect() }
        }
    }

    /** 按最长边 1080 采样解码，原图常常是 1000px+ 的 PNG，直接整张解会白吃内存 */
    private fun decode(bytes: ByteArray): Bitmap? {
        val bounds = BitmapFactory.Options().apply { inJustDecodeBounds = true }
        BitmapFactory.decodeByteArray(bytes, 0, bytes.size, bounds)
        var sample = 1
        val longest = maxOf(bounds.outWidth, bounds.outHeight)
        while (longest / sample > 1080) sample *= 2
        val opts = BitmapFactory.Options().apply {
            inSampleSize = sample
            inPreferredConfig = Bitmap.Config.ARGB_8888
        }
        return BitmapFactory.decodeByteArray(bytes, 0, bytes.size, opts)
    }
}

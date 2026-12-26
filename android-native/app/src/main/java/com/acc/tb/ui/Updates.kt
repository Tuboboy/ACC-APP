package com.acc.tb.ui

import android.content.Context
import android.content.Intent
import android.net.Uri
import androidx.core.content.FileProvider
import com.acc.tb.BuildConfig
import org.json.JSONObject
import java.io.File

/** App 内更新（Android 语义：下载 apk → 系统安装器） */
object Updates {
    data class Release(
        val version: String,
        val build: Int,
        val buildName: String?,
        val notes: String,
        val assetName: String,
        val size: Long,
        val url: String,
        val sha256: String?,
    ) {
        val id: String get() = version + "#" + build
        val display: String
            get() = when {
                !buildName.isNullOrEmpty() -> "v$version（build $buildName）"
                build > 0 -> "v$version（build $build）"
                else -> "v$version"
            }
    }

    /** DEBUG 调试用：指向自建清单，等效 iOS 的 ACC_UPDATE_FEED */
    var debugFeed: String? = null

    private val sources = listOf(
        "https://api.github.com/repos/Tuboboy/ACC-APP/releases/latest",
        "https://cdn.jsdelivr.net/gh/Tuboboy/ACC-APP@main/native-ios/version.json",
        "https://gh-proxy.com/https://raw.githubusercontent.com/Tuboboy/ACC-APP/main/native-ios/version.json",
    )

    /** 解析发布标签：v1.0.0-ios.21 → 1.0.0 / 21 */
    fun parseTag(tag: String, name: String?): Pair<String, Int> {
        var raw = tag
        if (raw.startsWith("v")) raw = raw.substring(1)
        var version = raw
        var build = 0
        val m = Regex("^([0-9]+(?:\\.[0-9]+)*)-(?:ios|native)(?:\\.([0-9]+))?$").find(raw)
        if (m != null) {
            version = m.groupValues[1]
            build = m.groupValues.getOrNull(2)?.toIntOrNull() ?: 0
        } else {
            val i = raw.indexOf("-ios").let { if (it < 0) raw.indexOf("-native") else it }
            if (i > 0) version = raw.substring(0, i)
        }
        if (build == 0 && !name.isNullOrEmpty()) {
            Regex("build\\s*([0-9]+)").find(name)?.let { build = it.groupValues[1].toIntOrNull() ?: 0 }
        }
        return version to build
    }

    private fun http(url: String, timeout: Int = 120, onProgress: ((Long, Long) -> Unit)? = null): ByteArray? {
        return try {
            val conn = (java.net.URL(url).openConnection() as java.net.HttpURLConnection).apply {
                connectTimeout = 15000
                readTimeout = timeout * 1000
                instanceFollowRedirects = true
                setRequestProperty("Accept", "*/*")
                setRequestProperty("User-Agent", "AiChaCha/${BuildConfig.VERSION_NAME}")
            }
            try {
                if (conn.responseCode >= 400) return null
                val total = conn.contentLengthLong
                val bytes = conn.inputStream.use { input ->
                    val out = java.io.ByteArrayOutputStream()
                    val buf = ByteArray(64 * 1024)
                    var got = 0L
                    while (true) {
                        val n = input.read(buf)
                        if (n <= 0) break
                        out.write(buf, 0, n)
                        got += n
                        onProgress?.invoke(got, total)
                    }
                    out.toByteArray()
                }
                bytes
            } finally {
                conn.disconnect()
            }
        } catch (e: Exception) {
            null
        }
    }

    /** 拉取远端最新版本；找不到 Android 包时返回 null */
    fun fetchLatest(): Pair<Release?, String> {
        var lastErr = "无可用的更新信息"
        for (src in (listOfNotNull(debugFeed) + sources)) {
            val data = http(src, 20) ?: continue
            val obj = runCatching { JSONObject(String(data, Charsets.UTF_8)) }.getOrNull() ?: continue
            // GitHub API 结构
            if (obj.has("tag_name")) {
                val (version, build) = parseTag(obj.optString("tag_name"), obj.optString("name"))
                val assets = obj.optJSONArray("assets") ?: continue
                for (i in 0 until assets.length()) {
                    val a = assets.optJSONObject(i) ?: continue
                    val n = a.optString("name").lowercase()
                    if (!n.endsWith(".apk")) continue
                    return Release(
                        version = version,
                        build = build,
                        buildName = Regex("build\\s*([0-9]+(?:-[0-9]+)?)")
                            .find(obj.optString("name"))?.groupValues?.get(1),
                        notes = obj.optString("body"),
                        assetName = a.optString("name"),
                        size = a.optLong("size"),
                        url = a.optString("browser_download_url"),
                        sha256 = null,
                    ) to ""
                }
                lastErr = "暂无安卓包"
                continue
            }
            // version.json 结构（android 块优先，其次顶层）
            val block = obj.optJSONObject("android")
            val b = if (block != null && block.optString("version").isNotEmpty()) block else {
                if (obj.optString("version").isNotEmpty()) obj else null
            } ?: continue
            val version = b.optString("version")
            val build = when (val raw = b.opt("build")) {
                is Number -> raw.toInt()
                is String -> raw.toIntOrNull() ?: 0
                else -> 0
            }
            val asset = b.optString("asset").ifEmpty { "ACC-$version-build$build-android.apk" }
            if (!asset.lowercase().endsWith(".apk")) {
                lastErr = "暂无安卓包"
                continue
            }
            return Release(
                version = version,
                build = build,
                buildName = b.optString("buildName").ifBlank { null },
                notes = b.optString("notes").ifEmpty { obj.optString("notes") },
                assetName = asset,
                size = b.optLong("size"),
                url = b.optString("url"),
                sha256 = b.optString("sha256").ifBlank { null },
            ) to ""
        }
        return null to lastErr
    }

    fun isNewer(r: Release): Boolean = r.build > BuildConfig.VERSION_CODE

    /** 下载到 cache/update，边下边回调进度 */
    fun download(ctx: Context, r: Release, onProgress: (Int, String) -> Unit): File? {
        if (r.url.isEmpty()) {
            onProgress(0, "清单没有下载地址")
            return null
        }
        val dir = File(ctx.cacheDir, "update").apply { mkdirs() }
        val out = File(dir, r.assetName.ifEmpty { "ACC-update.apk" })
        val data = http(r.url, 300) { got, total ->
            if (total > 0) {
                val pct = (got * 100 / total).toInt()
                onProgress(pct, "已下载 ${pct}%（${got / 1024 / 1024}MB / ${total / 1024 / 1024}MB）")
            } else {
                onProgress(0, "已下载 ${got / 1024 / 1024}MB")
            }
        }
        if (data == null || data.size < 1024) {
            onProgress(0, "下载失败，请检查网络")
            return null
        }
        // apk 校验：ZIP 头 PK
        if (!(data[0] == 0x50.toByte() && data[1] == 0x4B.toByte())) {
            onProgress(0, "下载的文件不是安装包，请稍后重试")
            return null
        }
        if (r.size > 0 && data.size.toLong() != r.size) {
            onProgress(0, "文件大小不一致（${data.size} ≠ ${r.size}），请重试")
            return null
        }
        out.writeBytes(data)
        return out
    }

    /** 拉起系统安装器 */
    fun install(ctx: Context, apk: File): String? {
        return try {
            val uri = FileProvider.getUriForFile(ctx, BuildConfig.APPLICATION_ID + ".files", apk)
            val i = Intent(Intent.ACTION_VIEW).apply {
                setDataAndType(uri, "application/vnd.android.package-archive")
                addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            }
            ctx.startActivity(i)
            null
        } catch (e: Exception) {
            "无法打开安装器：${e.message}"
        }
    }
}

package com.acc.tb.net

import android.content.ContentValues
import android.content.Context
import android.graphics.Bitmap
import android.os.Build
import android.os.Environment
import android.provider.MediaStore
import java.io.File

/**
 * 二维码存相册（长按触发）。
 *
 * Android 10+ 走 MediaStore 的 RELATIVE_PATH，不需要任何权限；
 * Android 9 及以下落 Pictures/ACC核查 再扫一遍媒体库（需要 WRITE_EXTERNAL_STORAGE，
 * 由调用方在切到该分支前申请）。
 */
object QrSaver {

    fun needsLegacyPermission(): Boolean = Build.VERSION.SDK_INT < Build.VERSION_CODES.Q

    fun save(ctx: Context, bmp: Bitmap, name: String): Boolean = runCatching {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) saveModern(ctx, bmp, name)
        else saveLegacy(ctx, bmp, name)
    }.getOrDefault(false)

    private fun saveModern(ctx: Context, bmp: Bitmap, name: String): Boolean {
        val resolver = ctx.contentResolver
        val values = ContentValues().apply {
            put(MediaStore.Images.Media.DISPLAY_NAME, name)
            put(MediaStore.Images.Media.MIME_TYPE, "image/png")
            put(MediaStore.Images.Media.RELATIVE_PATH, Environment.DIRECTORY_PICTURES + "/ACC核查")
            put(MediaStore.Images.Media.IS_PENDING, 1)
        }
        val uri = resolver.insert(MediaStore.Images.Media.EXTERNAL_CONTENT_URI, values) ?: return false
        return runCatching {
            resolver.openOutputStream(uri)!!.use { o -> bmp.compress(Bitmap.CompressFormat.PNG, 100, o) }
            val done = ContentValues().apply { put(MediaStore.Images.Media.IS_PENDING, 0) }
            resolver.update(uri, done, null, null)
            true
        }.getOrElse {
            runCatching { resolver.delete(uri, null, null) }
            false
        }
    }

    @Suppress("DEPRECATION")
    private fun saveLegacy(ctx: Context, bmp: Bitmap, name: String): Boolean {
        val dir = File(Environment.getExternalStoragePublicDirectory(Environment.DIRECTORY_PICTURES), "ACC核查")
        if (!dir.exists() && !dir.mkdirs()) return false
        val f = File(dir, name)
        f.outputStream().use { o -> bmp.compress(Bitmap.CompressFormat.PNG, 100, o) }
        runCatching {
            android.media.MediaScannerConnection.scanFile(ctx, arrayOf(f.absolutePath), arrayOf("image/png"), null)
        }
        return true
    }
}

package com.acc.tb.data

import android.content.Context
import java.io.File
import java.security.SecureRandom
import java.util.Locale
import javax.crypto.Cipher
import javax.crypto.Mac
import javax.crypto.spec.GCMParameterSpec
import javax.crypto.spec.SecretKeySpec

/**
 * 文件存储（对齐 iOS FileStore）
 *
 * 目录：files/爱查查/<用户名>/<类别目录>/；「核查结果」「报告」「压缩包」在本机加密落盘
 * （AES-GCM，密钥 = HKDF-SHA256(设备密钥, info=用户名)），附表原件与安装包不加密。
 */
enum class AccCat(val label: String, val dirName: String, val encrypted: Boolean) {
    Checks("核查结果", "核查结果", true),
    Annex("附表", "附表", false),
    Reports("报告", "报告", true),
    Zips("压缩包", "压缩包", true),
    Packages("安装包", "更新", false),
}

data class AccFile(
    val file: File,
    val size: Long,
    val date: Long,
    val encrypted: Boolean,
) {
    val name: String get() = file.name
    val ext: String get() = name.substringAfterLast('.', "").lowercase(Locale.US)
    val sizeText: String get() = FileStore.fmt(size)
    val dateText: String get() = FileStore.timeText(date)
}

object FileStore {

    private const val MAGIC = "ACCE"
    private const val SP_KEY = "acc.deviceSecret"
    private var deviceSecret: ByteArray? = null

    /** 当前登录用户名（目录隔离与密钥派生） */
    @Volatile
    var userName: String = ""
        private set

    fun setUser(ctx: Context, name: String) {
        val safe = safeUser(name)
        if (safe == userName) return
        userName = safe
    }

    fun safeUser(name: String): String = name
        .replace("/", "_").replace(":", "_").replace("\\", "_")
        .trim()

    private fun root(ctx: Context): File {
        val base = File(ctx.filesDir, "爱查查")
        return if (userName.isEmpty()) base else File(base, userName)
    }

    fun dir(ctx: Context, c: AccCat): File = File(root(ctx), c.dirName)

    fun list(ctx: Context, c: AccCat): List<AccFile> {
        val dirs = ArrayList<File>()
        dirs.add(dir(ctx, c))
        if (c == AccCat.Checks) {
            dirs.add(File(root(ctx), "问题清单"))
            dirs.add(File(root(ctx), "报告核对结果"))
        }
        val out = ArrayList<AccFile>()
        val seen = HashSet<String>()
        for (d in dirs) {
            val all = d.listFiles() ?: continue
            for (f in all) {
                if (!f.isFile || f.name.startsWith(".")) continue
                val ext = f.name.substringAfterLast('.', "").lowercase(Locale.US)
                if (c == AccCat.Packages && ext !in listOf("ipa", "tipa", "dmg", "zip", "apk")) continue
                if (c == AccCat.Annex && ext !in listOf("xlsx", "xlsm", "xls", "csv", "zip")) continue
                if (!seen.add(f.absolutePath)) continue
                val enc = c.encrypted && isEncrypted(f)
                out.add(AccFile(f, f.length(), f.lastModified(), enc))
            }
        }
        return out.sortedByDescending { it.date }
    }

    /** 保存到类别目录，同名自动加 -2、-3，不覆盖旧文件 */
    fun save(ctx: Context, data: ByteArray, name: String, c: AccCat): File? {
        val d = dir(ctx, c)
        d.mkdirs()
        var clean = name.replace("/", "_").replace(":", "_").ifBlank { "未命名" }
        var f = File(d, clean)
        val base = clean.substringBeforeLast('.', clean)
        val ext = clean.substringAfterLast('.', "")
        var i = 2
        while (f.exists()) {
            f = File(d, base + "-" + i + (if (ext.isEmpty()) "" else "." + ext))
            i++
        }
        return runCatching {
            f.writeBytes(if (c.encrypted) encrypt(ctx, data) else data)
            f
        }.getOrNull()
    }

    /** 同名只保留一份（附表原件这类重复上传不叠副本） */
    fun saveReplace(ctx: Context, data: ByteArray, name: String, c: AccCat): File? {
        val d = dir(ctx, c)
        d.mkdirs()
        val clean = name.replace("/", "_").replace(":", "_").ifBlank { "未命名" }
        val f = File(d, clean)
        return runCatching {
            f.writeBytes(if (c.encrypted) encrypt(ctx, data) else data)
            f
        }.getOrNull()
    }

    fun delete(f: AccFile): Boolean = f.file.delete()

    fun deleteAll(ctx: Context, c: AccCat): Int {
        val items = list(ctx, c)
        items.forEach { it.file.delete() }
        return items.size
    }

    fun totalSize(ctx: Context, c: AccCat): Long = list(ctx, c).sumOf { it.size }

    /** 读明文：加密记录用当前用户密钥解密，失败返回 null */
    fun read(ctx: Context, f: AccFile): ByteArray? = runCatching {
        val blob = f.file.readBytes()
        if (f.encrypted) decrypt(ctx, blob) else blob
    }.getOrNull()

    /** 明文写到 cache 下，供系统应用打开（Android 没有 QuickLook，用 ACTION_VIEW） */
    fun plainCopy(ctx: Context, data: ByteArray, name: String): File? = runCatching {
        val d = File(ctx.cacheDir, "acc-preview")
        d.mkdirs()
        val f = File(d, name)
        f.writeBytes(data)
        f
    }.getOrNull()

    // MARK: - 加解密

    private fun secret(ctx: Context): ByteArray {
        deviceSecret?.let { return it }
        val sp = ctx.getSharedPreferences("acc", Context.MODE_PRIVATE)
        val saved = sp.getString(SP_KEY, null)
        val bytes = if (saved != null && saved.length == 64) {
            saved.chunked(2).map { it.toInt(16).toByte() }.toByteArray()
        } else {
            ByteArray(32).also { SecureRandom().nextBytes(it) }.also { b ->
                sp.edit().putString(SP_KEY, b.joinToString("") { "%02x".format(it) }).apply()
            }
        }
        deviceSecret = bytes
        return bytes
    }

    /** HKDF-SHA256（salt = 32 个 0，info = 用户名，输出 32 字节），与 iOS CryptoKit 一致 */
    private fun key(ctx: Context, user: String): ByteArray {
        val mac = Mac.getInstance("HmacSHA256")
        mac.init(SecretKeySpec(ByteArray(32), "HmacSHA256"))
        val prk = mac.doFinal(secret(ctx))
        mac.init(SecretKeySpec(prk, "HmacSHA256"))
        mac.update(user.toByteArray(Charsets.UTF_8))
        mac.update(1)
        return mac.doFinal()
    }

    private fun encrypt(ctx: Context, data: ByteArray): ByteArray {
        val nonce = ByteArray(12).also { SecureRandom().nextBytes(it) }
        val cipher = Cipher.getInstance("AES/GCM/NoPadding")
        cipher.init(Cipher.ENCRYPT_MODE, SecretKeySpec(key(ctx, userName), "AES"), GCMParameterSpec(128, nonce))
        val out = cipher.doFinal(data)
        return MAGIC.toByteArray(Charsets.UTF_8) + nonce + out
    }

    private fun decrypt(ctx: Context, blob: ByteArray): ByteArray {
        if (blob.size <= MAGIC.length + 12 + 16) return blob
        if (String(blob, 0, MAGIC.length, Charsets.UTF_8) != MAGIC) return blob
        val nonce = blob.copyOfRange(MAGIC.length, MAGIC.length + 12)
        val body = blob.copyOfRange(MAGIC.length + 12, blob.size)
        val cipher = Cipher.getInstance("AES/GCM/NoPadding")
        cipher.init(Cipher.DECRYPT_MODE, SecretKeySpec(key(ctx, userName), "AES"), GCMParameterSpec(128, nonce))
        return cipher.doFinal(body)
    }

    private fun isEncrypted(f: File): Boolean = runCatching {
        f.inputStream().use { ins ->
            val head = ByteArray(MAGIC.length)
            ins.read(head) == MAGIC.length && String(head, Charsets.UTF_8) == MAGIC
        }
    }.getOrDefault(false)

    // MARK: - 格式化

    fun fmt(bytes: Long): String = when {
        bytes >= 1024L * 1024L -> String.format(Locale.US, "%.1f MB", bytes / 1048576.0)
        bytes >= 1024L -> String.format(Locale.US, "%.0f KB", bytes / 1024.0)
        else -> "$bytes B"
    }

    fun timeText(ms: Long): String =
        java.text.SimpleDateFormat("MM-dd HH:mm", Locale.US).format(java.util.Date(ms))
}

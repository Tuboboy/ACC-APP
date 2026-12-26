package com.acc.tb.net

import android.content.Context
import android.util.Base64
import com.acc.tb.rep.ReportPack
import org.json.JSONObject
import java.io.File
import java.security.MessageDigest

/**
 * 排版预览：把 docx 交给站点转成 PDF（服务端 soffice），端上按页渲染。
 *
 * 为什么要走服务端：安卓没有 iOS QuickLook 那样的 Office 渲染器，端内自研解析只能拿到纯文字，
 * 表格、字号、缩进、签章位置全丢。转成 PDF 后由系统 PdfRenderer 出图，观感就是 Word 打印出来的样子。
 *
 * 两级缓存：
 * - 本地：[cacheFile] 里按内容 sha256 存一份 PDF，第二次打开同一个文件是秒开的，断网也能看；
 * - 服务端：DATA_DIR/office/<sha>.pdf，端上缓存被清掉时先按 sha 问一次，命中就不再上传、不再转换。
 *
 * 服务端没装 office 容器时接口返回 501，这里统一返回错误，由界面退回纯文本预览，不影响原有功能。
 */
object OfficeApi {

    data class Res(val bytes: ByteArray?, val err: String, val cached: Boolean = false)

    private const val MAX_PDF = 26 * 1024 * 1024

    fun sha256(b: ByteArray): String {
        val md = MessageDigest.getInstance("SHA-256").digest(b)
        val sb = StringBuilder(64)
        md.forEach { sb.append(String.format("%02x", it)) }
        return sb.toString()
    }

    private fun dir(ctx: Context): File =
        File(ctx.cacheDir, "officepdf").apply { if (!exists()) mkdirs() }

    fun cacheFile(ctx: Context, sha: String): File = File(dir(ctx), "$sha.pdf")

    fun localPdf(ctx: Context, sha: String): File? =
        cacheFile(ctx, sha).takeIf { it.isFile && it.length() > 1024 }

    /** 取 PDF：先本地 → 再问服务端缓存（按 sha）→ 最后上传转换 */
    fun prepare(ctx: Context, name: String, bytes: ByteArray): Res {
        val sha = sha256(bytes)
        localPdf(ctx, sha)?.let { return Res(it.readBytes(), "", true) }

        // 1) 服务端已有同一份文件的转换结果：只要 sha，不用再传正文
        var (code, obj, netErr) = ReportPack.request("/api/office/pdf?sha=$sha", "GET", null, 15, siteFirst = true)
        if (code == 401) {
            val fresh = ReportPack.sidProvider?.invoke().orEmpty()
            if (fresh.isNotEmpty()) {
                ReportPack.sid = fresh
                val again = ReportPack.request("/api/office/pdf?sha=$sha", "GET", null, 15, siteFirst = true)
                code = again.first; obj = again.second; netErr = again.third
            }
        }
        if (code == 200) {
            decode(ctx, sha, obj)?.let { return Res(it, "", true) }
        }

        // 2) 现转：把文件本体传上去
        if (bytes.size > 20 * 1024 * 1024) return Res(null, "文件超过 20MB，服务器不接受转换，请用其他应用打开")
        val body = JSONObject().apply {
            put("name", name)
            put("b64", Base64.encodeToString(bytes, Base64.NO_WRAP))
        }
        val post = JSONObject().let { _ ->
            ReportPack.request("/api/office/pdf", "POST", body, 180, siteFirst = true)
        }
        var pCode = post.first
        var pObj = post.second
        if (pCode == 401) {
            val fresh = ReportPack.sidProvider?.invoke().orEmpty()
            if (fresh.isNotEmpty()) {
                ReportPack.sid = fresh
                val again = ReportPack.request("/api/office/pdf", "POST", body, 180, siteFirst = true)
                pCode = again.first; pObj = again.second
            }
        }
        if (pCode == 501) return Res(null, "服务器未开启排版预览，已切纯文本")
        if (pCode == 200) {
            decode(ctx, sha, pObj)?.let { return Res(it, "") }
            return Res(null, "服务器返回的内容不是 PDF")
        }
        if (pCode < 0) return Res(null, "排版预览转换超时/无法连接（${netErr.ifBlank { "网络错误" }}）")
        return Res(null, "排版预览转换失败（HTTP $pCode）")
    }

    private fun decode(ctx: Context, sha: String, obj: JSONObject?): ByteArray? {
        val b64 = obj?.optString("b64").orEmpty()
        if (b64.length < 1024) return null
        if (b64.length > MAX_PDF) return null
        val pdf = runCatching { Base64.decode(b64, Base64.NO_WRAP) }.getOrNull() ?: return null
        if (pdf.size < 5 || String(pdf, 0, 4, Charsets.ISO_8859_1) != "%PDF") return null
        runCatching { cacheFile(ctx, sha).writeBytes(pdf) }
        return pdf
    }
}

package com.acc.tb.ui

import android.annotation.SuppressLint
import android.os.Handler
import android.os.Looper
import android.webkit.JavascriptInterface
import android.webkit.WebResourceRequest
import android.webkit.WebResourceResponse
import android.webkit.WebSettings
import android.webkit.WebView
import android.webkit.WebViewClient
import androidx.compose.runtime.Composable
import androidx.compose.runtime.remember
import androidx.compose.ui.Modifier
import androidx.compose.ui.viewinterop.AndroidView
import java.io.ByteArrayInputStream
import com.acc.tb.BuildConfig
import java.io.File

/**
 * 端内 Word 排版预览（不走服务器、不依赖系统 Office）。
 *
 * 做法：assets/docx 里放 ooxml-pages（MIT）打成的单文件 bundle + 样式 + 一个壳页面，
 * 壳页面用 fetch('./doc') 取文档，交给 ooxml-pages 按 Word 规则分页、逐页绘制；
 * 文档字节由一个虚拟域名 https://acc-docx.local/doc 提供（shouldInterceptRequest 直接读磁盘文件，
 * 既不用把几 MB 内容塞进 base64，也没有跨域问题）。渲染完把 {pages, layoutMs, ...} 回传给 Kotlin。
 */
private const val DOCX_ORIGIN = "https://acc-docx.local/"

@SuppressLint("SetJavaScriptEnabled")
@Composable
fun DocxWebPreview(
    file: File,
    modifier: Modifier = Modifier,
    onReady: (pages: Int, layoutMs: Int, drawMs: Int) -> Unit = { _, _, _ -> },
    onFailed: (String) -> Unit = {},
) {
    val main = remember { Handler(Looper.getMainLooper()) }
    AndroidView(
        modifier = modifier,
        factory = { ctx ->
            if (BuildConfig.DEBUG) WebView.setWebContentsDebuggingEnabled(true)
            WebView(ctx).apply {
                setBackgroundColor(0xFFEEF1F6.toInt())
                settings.apply {
                    javaScriptEnabled = true
                    domStorageEnabled = true
                    useWideViewPort = true
                    loadWithOverviewMode = false
                    setSupportZoom(true)
                    builtInZoomControls = true
                    displayZoomControls = false
                    allowFileAccess = false
                    allowContentAccess = false
                    cacheMode = WebSettings.LOAD_NO_CACHE
                    textZoom = 100
                }
                isVerticalScrollBarEnabled = true
                webChromeClient = object : android.webkit.WebChromeClient() {
                    override fun onConsoleMessage(m: android.webkit.ConsoleMessage): Boolean {
                        android.util.Log.i("ACC_DOCX_JS", "${m.messageLevel()} ${m.message()} @${m.lineNumber()}")
                        return true
                    }
                }
                webViewClient = object : WebViewClient() {
                    override fun shouldInterceptRequest(
                        view: WebView,
                        request: WebResourceRequest,
                    ): WebResourceResponse? {
                        val path = request.url?.path ?: return null
                        return when (path) {
                            "/doc" -> WebResourceResponse(
                                "application/vnd.openxmlformats-officedocument.wordprocessingml.document",
                                null,
                                200,
                                "OK",
                                mapOf("Content-Length" to file.length().toString()),
                                runCatching { file.inputStream() }.getOrElse { ByteArrayInputStream(ByteArray(0)) },
                            )
                            "/view.html" -> asset(ctx, "docx/view.html", "text/html", "utf-8")
                            "/bundle.js" -> asset(ctx, "docx/bundle.js", "application/javascript", "utf-8")
                            "/docx.css" -> asset(ctx, "docx/docx.css", "text/css", "utf-8")
                            else -> null
                        }
                    }
                }
                addJavascriptInterface(
                    object {
                        @JavascriptInterface
                        fun ready(json: String) {
                            val pages = Regex("\"pages\":(\\d+)").find(json)?.groupValues?.get(1)?.toIntOrNull() ?: 0
                            val layout = Regex("\"layoutMs\":(\\d+)").find(json)?.groupValues?.get(1)?.toIntOrNull() ?: 0
                            val draw = Regex("\"drawMs\":(\\d+)").find(json)?.groupValues?.get(1)?.toIntOrNull() ?: 0
                            if (BuildConfig.DEBUG) android.util.Log.i("ACC_DOCX", "ready pages=$pages layout=${layout}ms draw=${draw}ms")
                            main.post { onReady(pages, layout, draw) }
                        }

                        @JavascriptInterface
                        fun log(msg: String) {
                            android.util.Log.i("ACC_DOCX_DBG", msg)
                        }

                        @JavascriptInterface
                        fun failed(msg: String) {
                            android.util.Log.w("ACC_DOCX", "failed: $msg")
                            main.post { onFailed(msg) }
                        }
                    },
                    "ACCAndroid",
                )
                loadUrl(DOCX_ORIGIN + "view.html")
            }
        },
        onRelease = { runCatching { it.destroy() } },
    )
}

private fun asset(ctx: android.content.Context, path: String, mime: String, enc: String): WebResourceResponse? =
    runCatching {
        WebResourceResponse(mime, enc, 200, "OK", mapOf("Cache-Control" to "no-cache"), ctx.assets.open(path))
    }.getOrNull()

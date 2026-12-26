package com.acc.tb.ui

import android.annotation.SuppressLint
import android.view.ViewGroup
import android.webkit.CookieManager
import android.webkit.WebChromeClient
import android.webkit.WebView
import android.webkit.WebViewClient
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.runtime.Composable
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.remember
import androidx.compose.ui.Modifier
import androidx.compose.ui.viewinterop.AndroidView
import com.acc.tb.BuildConfig

/**
 * App 内网页版（对齐 iOS 的 WebController）：用同一个 CookieManager 带着登录态打开站点，
 * 顶栏、模块导航、管理浮层都在。返回按钮回上一级设置页。
 */
@SuppressLint("SetJavaScriptEnabled")
@Composable
fun AppWebPage(path: String) {
    val progress = remember { mutableIntStateOf(0) }
    Box(Modifier.fillMaxSize()) {
        AndroidView(
            factory = { ctx ->
                // 与常驻会话 WebView 共用 Cookie，打开即为已登录状态
                CookieManager.getInstance().setAcceptCookie(true)
                WebView(ctx).apply {
                    layoutParams = ViewGroup.LayoutParams(
                        ViewGroup.LayoutParams.MATCH_PARENT,
                        ViewGroup.LayoutParams.MATCH_PARENT,
                    )
                    settings.javaScriptEnabled = true
                    settings.domStorageEnabled = true
                    settings.loadWithOverviewMode = true
                    settings.useWideViewPort = true
                    settings.setSupportZoom(false)
                    settings.userAgentString = settings.userAgentString + " ACCApp/Android"
                    webChromeClient = object : WebChromeClient() {
                        override fun onProgressChanged(view: WebView?, newProgress: Int) {
                            progress.intValue = newProgress
                        }
                    }
                    webViewClient = object : WebViewClient() {
                        override fun onPageFinished(view: WebView?, url: String?) {
                            progress.intValue = 100
                        }
                    }
                    loadUrl(BuildConfig.SITE_BASE + path)
                }
            },
            modifier = Modifier.fillMaxSize(),
        )
    }
}

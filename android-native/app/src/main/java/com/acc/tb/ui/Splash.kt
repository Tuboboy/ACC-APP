package com.acc.tb.ui

import android.content.Context
import android.net.ConnectivityManager
import android.net.NetworkCapabilities
import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.FastOutSlowInEasing
import androidx.compose.animation.core.tween
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.acc.tb.R
import kotlinx.coroutines.delay

/** 冷启动白纱只需第一次：进程内记住是否已经淡出过（登录中的二次 loading 不再闪白） */
private object SplashState {
    var veilDone = false
}

/**
 * 品牌启动页（对齐 iOS RootView.SplashView 的常规版）：
 * 浅色渐变 + 左下淡蓝光斑 + 居中的 LaunchMark + 「爱查查」+ 可选进度胶囊 + 底部 IPv6 徽标。
 *
 * 冷启动时先盖一层同色白纱，再 0.4s 淡出 —— 接住系统启动屏切到这里的那一跳，
 * 变成一次柔和的明暗过渡；登录中的 compact 版不再盖白纱。
 */
@Composable
fun SplashView(caption: String? = null, compact: Boolean = false) {
    val ctx = LocalContext.current
    val blue = Color(0xFF2F6FED)
    var ipv6 by remember { mutableStateOf(hasIpv6(ctx)) }
    // 网络状态是异步变的，启动页停留期间也跟着刷一次
    LaunchedEffect(Unit) {
        while (true) {
            ipv6 = hasIpv6(ctx)
            delay(3000)
        }
    }

    val veil = remember { Animatable(if (SplashState.veilDone || compact) 0f else 1f) }
    LaunchedEffect(Unit) {
        if (compact) {
            SplashState.veilDone = true
            return@LaunchedEffect
        }
        if (veil.value > 0f) {
            SplashState.veilDone = true
            delay(40)
            veil.animateTo(0f, tween(durationMillis = 400, easing = FastOutSlowInEasing))
        }
    }

    Box(Modifier.fillMaxSize()) {
        // 底：白 → 浅蓝的竖向渐变
        Box(
            Modifier.fillMaxSize().background(
                Brush.verticalGradient(listOf(Color(0xFFF7FAFF), Color.White)),
            ),
        )
        // 左下淡蓝光斑（iOS 是 360pt 圆 + 90 blur，这里用径向渐变等价）
        Canvas(Modifier.fillMaxSize()) {
            val r = size.width * 0.95f
            val c = Offset(size.width * 0.18f, size.height * 0.78f)
            drawCircle(
                brush = Brush.radialGradient(
                    colors = listOf(Color(0xFF5B93E6).copy(alpha = 0.16f), Color.Transparent),
                    center = c,
                    radius = r,
                ),
                radius = r,
                center = c,
            )
        }

        Column(
            Modifier
                .fillMaxSize()
                .statusBarsPadding()
                .padding(horizontal = 24.dp),
            horizontalAlignment = Alignment.CenterHorizontally,
            verticalArrangement = Arrangement.Center,
        ) {
            Image(
                painter = painterResource(R.drawable.login_mark),
                contentDescription = "爱查查",
                modifier = Modifier.width(if (compact) 168.dp else 210.dp),
            )
            if (!compact) {
                Spacer(Modifier.height(18.dp))
                Text("爱查查", fontSize = 17.sp, fontWeight = FontWeight.SemiBold, color = Color(0xFF29323F))
            }
            if (caption != null) {
                Spacer(Modifier.height(if (compact) 16.dp else 22.dp))
                Row(
                    Modifier
                        .clip(RoundedCornerShape(50))
                        .background(Color.White.copy(alpha = 0.85f))
                        .border(0.8.dp, Color(0xFFDCE6FA), RoundedCornerShape(50))
                        .height(38.dp)
                        .padding(horizontal = 16.dp),
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(9.dp),
                ) {
                    CircularProgressIndicator(Modifier.size(14.dp), strokeWidth = 2.dp, color = blue)
                    Text(caption, fontSize = 13.sp, fontWeight = FontWeight.Medium, color = Color(0xFF5C697F))
                }
            }
        }

        // 底部 IPv6 徽标：有 IPv6 走品牌蓝，只有 IPv4 时灰掉
        Row(
            Modifier
                .align(Alignment.BottomCenter)
                .navigationBarsPadding()
                .padding(bottom = 26.dp)
                .clip(RoundedCornerShape(50))
                .background(Color.White.copy(alpha = 0.75f))
                .border(0.8.dp, Color(0xFFDCE6FA), RoundedCornerShape(50))
                .height(26.dp)
                .padding(horizontal = 12.dp),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(6.dp),
        ) {
            AccGlyph("antenna", if (ipv6) blue else Color(0xFF9EA6B3), 12.dp, 1.6f)
            Text(
                "IPv6",
                fontSize = 12.sp,
                fontWeight = FontWeight.SemiBold,
                fontFamily = FontFamily.Monospace,
                color = if (ipv6) blue else Color(0xFF9EA6B3),
            )
        }

        // 冷启动白纱
        if (veil.value > 0f) {
            Box(
                Modifier
                    .fillMaxSize()
                    .background(Color(0xFFF8FAFD).copy(alpha = veil.value)),
            )
        }
    }
}

/** 当前活动网络是否拿到 IPv6 地址（对应 iOS NetworkMonitor.hasIPv6） */
fun hasIpv6(ctx: Context): Boolean {
    return runCatching {
        val cm = ctx.getSystemService(Context.CONNECTIVITY_SERVICE) as ConnectivityManager
        val net = cm.activeNetwork ?: return false
        val caps = cm.getNetworkCapabilities(net) ?: return false
        if (!caps.hasCapability(NetworkCapabilities.NET_CAPABILITY_INTERNET)) return false
        val lp = cm.getLinkProperties(net) ?: return false
        lp.linkAddresses.any { la ->
            val a = la.address
            a is java.net.Inet6Address && !a.isLinkLocalAddress && !a.isAnyLocalAddress
        }
    }.getOrDefault(false)
}

package com.acc.tb.ui

import android.Manifest
import android.content.pm.PackageManager
import android.graphics.Bitmap
import android.os.Build
import android.widget.Toast
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.ExperimentalFoundationApi
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.combinedClickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.ui.window.Dialog
import com.acc.tb.net.QrLoader
import com.acc.tb.net.QrSaver
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext

/** 微信 / QQ 分段控件（联系作者与联系管理员共用） */
@Composable
fun QrSegTabs(tab: String, onChange: (String) -> Unit, modifier: Modifier = Modifier) {
    Row(
        modifier
            .clip(RoundedCornerShape(11.dp))
            .background(Acc.Muted2.copy(alpha = 0.12f))
            .padding(3.dp),
    ) {
        listOf("wx" to "微信", "qq" to "QQ").forEach { (k, label) ->
            val on = tab == k
            Box(
                Modifier
                    .weight(1f)
                    .height(32.dp)
                    .clip(RoundedCornerShape(9.dp))
                    .background(if (on) Acc.Surface else Color.Transparent)
                    .clickable { onChange(k) },
                contentAlignment = Alignment.Center,
            ) {
                Text(
                    label,
                    fontSize = 13.sp,
                    fontWeight = if (on) FontWeight.SemiBold else FontWeight.Normal,
                    color = if (on) Acc.Ink else Acc.Muted,
                    maxLines = 1,
                    overflow = TextOverflow.Clip,
                )
            }
        }
    }
}

/**
 * 二维码图：内存 → 磁盘 → 网络，弹层打开时两张一起预取，所以切到另一半基本立刻出图。
 * 长按存相册（Android 10+ 免权限；9 及以下先要存储权限）。
 */
@OptIn(ExperimentalFoundationApi::class)
@Composable
fun QrBox(k: String, box: Dp = 240.dp, image: Dp = 206.dp) {
    val ctx = LocalContext.current
    val scope = rememberCoroutineScope()

    // 关键：状态必须跟着 k 走。之前用 produceState(…, k) 时状态对象被 remember 复用，
    // 切到 QQ 时还是微信那张图（value 非空就不再覆盖），这就是「切 QQ 不加载」的根因。
    var bmp by remember(k) { mutableStateOf(QrLoader.quick(ctx, k)) }
    var failed by remember(k) { mutableStateOf(bmp == null && QrLoader.failed(k)) }
    var savedTip by remember(k) { mutableStateOf(false) }

    // 长按保存（老系统先申请一次存储权限）
    fun doSave(b: Bitmap) {
        val name = "ACC-" + (if (k == "qq") "QQ" else "微信") + "-" +
            java.text.SimpleDateFormat("yyyyMMdd-HHmmss", java.util.Locale.CHINA).format(java.util.Date()) + ".png"
        val ok = QrSaver.save(ctx, b, name)
        Toast.makeText(
            ctx,
            if (ok) "已保存到相册（图片/ACC核查）" else "保存失败，请稍后再试",
            Toast.LENGTH_SHORT,
        ).show()
        if (ok) savedTip = true
    }

    var pending by remember { mutableStateOf<Bitmap?>(null) }
    val permLauncher = rememberLauncherForActivityResult(
        ActivityResultContracts.RequestPermission(),
    ) { granted ->
        val b = pending
        pending = null
        if (granted && b != null) doSave(b)
        else if (!granted) Toast.makeText(ctx, "没有存储权限，无法保存到相册", Toast.LENGTH_SHORT).show()
    }

    fun onLongPress() {
        val b = bmp ?: return
        if (QrSaver.needsLegacyPermission()) {
            val granted = ctx.checkSelfPermission(
                Manifest.permission.WRITE_EXTERNAL_STORAGE,
            ) == PackageManager.PERMISSION_GRANTED
            if (granted) doSave(b) else {
                pending = b
                permLauncher.launch(Manifest.permission.WRITE_EXTERNAL_STORAGE)
            }
        } else {
            doSave(b)
        }
    }

    LaunchedEffect(k) {
        // 弹层一打开就把两张都预取，切 tab 不再等网络
        withContext(Dispatchers.IO) { QrLoader.prefetch(ctx) }
        if (bmp == null) {
            val b = withContext(Dispatchers.IO) { QrLoader.loadBlocking(ctx, k) }
            if (b != null) {
                bmp = b
                failed = false
            } else {
                failed = true
            }
        }
    }

    Box(
        Modifier
            .size(box)
            .clip(RoundedCornerShape(18.dp))
            .background(Acc.Muted2.copy(alpha = 0.10f))
            .combinedClickable(
                onClick = { /* 单击不做事，避免误触 */ },
                onLongClick = { onLongPress() },
            ),
        contentAlignment = Alignment.Center,
    ) {
        val b = bmp
        if (b != null) {
            Image(
                bitmap = b.asImageBitmap(),
                contentDescription = "二维码",
                modifier = Modifier.size(image),
                contentScale = ContentScale.Fit,
            )
        } else if (failed) {
            Column(horizontalAlignment = Alignment.CenterHorizontally) {
                Text("二维码没取到", fontSize = 12.sp, color = Acc.Muted)
                Spacer(Modifier.height(6.dp))
                Box(
                    Modifier
                        .clip(RoundedCornerShape(9.dp))
                        .background(Acc.Brand.copy(alpha = 0.10f))
                        .clickable {
                            failed = false
                            scope.launch {
                                val again = withContext(Dispatchers.IO) { QrLoader.loadBlocking(ctx, k) }
                                if (again != null) {
                                    bmp = again
                                    failed = false
                                } else {
                                    failed = true
                                }
                            }
                        }
                        .padding(horizontal = 12.dp, vertical = 4.dp),
                ) { Text("重试", fontSize = 12.sp, color = Acc.Brand) }
            }
        } else {
            CircularProgressIndicator(Modifier.size(20.dp), strokeWidth = 2.dp, color = Acc.Brand)
        }
        if (savedTip) {
            Box(
                Modifier
                    .clip(RoundedCornerShape(10.dp))
                    .background(Color(0xCC111318))
                    .padding(horizontal = 10.dp, vertical = 5.dp),
            ) {
                Text("已存相册", fontSize = 11.5.sp, color = Color.White)
            }
            LaunchedEffect(Unit) {
                kotlinx.coroutines.delay(1600)
                savedTip = false
            }
        }
    }
}

/** 联系管理员：对齐 iOS ContactAdminSheet（微信 / QQ 二维码，登录页用） */
@Composable
fun ContactAdminDialog(onDismiss: () -> Unit) {
    var tab by remember { mutableStateOf("wx") }
    AccSheetHost(onDismiss = onDismiss, grabber = true) {
        val close = sheetClose()
        Column(
            Modifier
                .fillMaxWidth()
                .padding(start = 18.dp, end = 18.dp, top = 12.dp, bottom = 16.dp),
            horizontalAlignment = Alignment.CenterHorizontally,
        ) {
            Text("联系管理员", fontSize = 17.sp, fontWeight = FontWeight.SemiBold, color = Acc.Ink)
            Text("加微信或 QQ，让管理员开通 / 找回账号", fontSize = 11.5.sp, color = Acc.Muted2)
            Spacer(Modifier.height(16.dp))
            QrSegTabs(tab, { tab = it }, Modifier.fillMaxWidth())
            Spacer(Modifier.height(14.dp))
            QrBox(tab, box = 236.dp, image = 202.dp)
            Spacer(Modifier.height(10.dp))
            Text("长按二维码可保存到相册，或用另一台手机扫码添加", fontSize = 12.sp, color = Acc.Muted2)
            Spacer(Modifier.height(16.dp))
            Box(
                Modifier
                    .fillMaxWidth()
                    .height(42.dp)
                    .clip(RoundedCornerShape(13.dp))
                    .background(Acc.Muted2.copy(alpha = 0.14f))
                    .clickable { close() },
                contentAlignment = Alignment.Center,
            ) { Text("关闭", fontSize = 14.sp, color = Acc.Muted) }
        }
    }
}

/** 复制进剪贴板的小工具（联系作者 / 联系管理员共用） */
fun copyToClipboard(ctx: android.content.Context, label: String, v: String) {
    val cm = ctx.getSystemService(android.content.Context.CLIPBOARD_SERVICE) as android.content.ClipboardManager
    cm.setPrimaryClip(android.content.ClipData.newPlainText(label, v))
}

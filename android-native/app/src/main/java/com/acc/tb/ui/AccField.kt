package com.acc.tb.ui

import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.interaction.collectIsFocusedAsState
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.text.input.PasswordVisualTransformation
import androidx.compose.ui.text.input.VisualTransformation
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.ui.unit.sp

/**
 * 全站统一输入框：浅底填充 + 折角 10dp + 聚焦蓝描边。
 *
 * 不用 Material3 的 OutlinedTextField —— 它左右各 16dp 内边距、默认高度 56dp，
 * 放进「年 / 序号 / 月 日」这种窄格会把 2026、序号裁掉一半；
 * 而且默认描边是硬灰线，和站点的浅色卡片不搭。
 */
@Composable
fun AccInput(
    value: String,
    onChange: (String) -> Unit,
    placeholder: String = "",
    modifier: Modifier = Modifier,
    numeric: Boolean = false,
    numericDecimal: Boolean = false,
    align: TextAlign = TextAlign.Start,
    suffix: String = "",
    secret: Boolean = false,
    enabled: Boolean = true,
    height: Int = 44,
) {
    val interaction = remember { MutableInteractionSource() }
    val focused by interaction.collectIsFocusedAsState()
    Box(
        modifier
            .height(height.dp)
            .clip(RoundedCornerShape(10.dp))
            .background(if (focused) Acc.Surface else Acc.FieldBg)
            .border(1.dp, if (focused) Acc.Brand else Acc.Border, RoundedCornerShape(10.dp)),
        contentAlignment = if (align == TextAlign.Center) Alignment.Center else Alignment.CenterStart,
    ) {
        BasicTextField(
            value = value,
            onValueChange = onChange,
            singleLine = true,
            enabled = enabled,
            interactionSource = interaction,
            textStyle = TextStyle(
                fontSize = 14.sp,
                color = Acc.Ink,
                textAlign = align,
                fontWeight = FontWeight.Medium,
            ),
            cursorBrush = SolidColor(Acc.Brand),
            visualTransformation = if (secret) PasswordVisualTransformation() else VisualTransformation.None,
            keyboardOptions = KeyboardOptions(
                keyboardType = when {
                    secret -> KeyboardType.Password
                    numericDecimal -> KeyboardType.Decimal
                    numeric -> KeyboardType.Number
                    else -> KeyboardType.Text
                },
                imeAction = ImeAction.Next,
            ),
            modifier = Modifier.fillMaxWidth().padding(horizontal = 10.dp),
            decorationBox = { inner ->
                Row(verticalAlignment = Alignment.CenterVertically, modifier = Modifier.fillMaxWidth()) {
                    Box(
                        contentAlignment = if (align == TextAlign.Center) Alignment.Center else Alignment.CenterStart,
                        modifier = Modifier.weight(1f),
                    ) {
                        if (value.isEmpty() && placeholder.isNotEmpty()) {
                            Text(placeholder, fontSize = 12.5.sp, color = Acc.Muted2, maxLines = 1)
                        }
                        inner()
                    }
                    if (suffix.isNotEmpty()) {
                        Text(suffix, fontSize = 12.sp, color = Acc.Muted2, maxLines = 1)
                    }
                }
            },
        )
    }
}

/** 左标签 + 输入框：标签列宽固定，输入框吃满剩余宽度 */
@Composable
fun AccLabeledField(
    label: String,
    value: String,
    onChange: (String) -> Unit,
    placeholder: String = "",
    numeric: Boolean = false,
    suffix: String = "",
    secret: Boolean = false,
    labelWidth: Int = 64,
) {
    Row(verticalAlignment = Alignment.CenterVertically, modifier = Modifier.fillMaxWidth()) {
        Text(label, fontSize = 12.sp, color = Acc.Muted2, modifier = Modifier.width(labelWidth.dp))
        AccInput(
            value = value,
            onChange = onChange,
            placeholder = placeholder,
            modifier = Modifier.weight(1f).padding(start = 10.dp),
            numeric = numeric,
            numericDecimal = numeric,
            suffix = suffix,
            secret = secret,
        )
    }
}

/** 多行正文输入（模板正文、公告、留言这类长文本用；AccInput 是单行的） */
@Composable
fun AccTextArea(
    value: String,
    onChange: (String) -> Unit,
    modifier: Modifier = Modifier,
    placeholder: String = "",
) {
    val interaction = remember { MutableInteractionSource() }
    val focused by interaction.collectIsFocusedAsState()
    Box(
        modifier
            .clip(RoundedCornerShape(12.dp))
            .background(if (focused) Acc.Surface else Acc.FieldBg)
            .border(1.dp, if (focused) Acc.Brand else Acc.Border, RoundedCornerShape(12.dp)),
    ) {
        if (value.isEmpty() && placeholder.isNotEmpty()) {
            Text(
                placeholder,
                fontSize = 13.sp, color = Acc.Muted2,
                modifier = Modifier.padding(horizontal = 14.dp, vertical = 12.dp),
            )
        }
        BasicTextField(
            value = value,
            onValueChange = onChange,
            interactionSource = interaction,
            textStyle = TextStyle(fontSize = 13.sp, lineHeight = 20.sp, color = Acc.Ink),
            cursorBrush = SolidColor(Acc.Brand),
            modifier = Modifier.fillMaxSize().padding(horizontal = 14.dp, vertical = 12.dp),
        )
    }
}

/**
 * 多行写作用输入卡（留言板、回复、编辑共用）：浅底卡片 + 聚焦柔光描边 +
 * 右下角渐变发送键 + 字数计数。故意不用 Material 的 OutlinedTextField：
 * 它四角是硬灰描边、内边距固定 16dp，塞进卡片里显得又方又丑。
 */
@Composable
fun AccComposer(
    value: String,
    onChange: (String) -> Unit,
    modifier: Modifier = Modifier,
    placeholder: String = "写点什么…",
    maxLength: Int = 500,
    sending: Boolean = false,
    sendLabel: String = "发布",
    minHeight: Int = 56,
    maxHeight: Int = 140,
    showSend: Boolean = true,
    onSend: () -> Unit,
) {
    val interaction = remember { MutableInteractionSource() }
    val focused by interaction.collectIsFocusedAsState()
    val canSend = !sending && value.isNotBlank()
    val shape = RoundedCornerShape(18.dp)
    Column(
        modifier
            .fillMaxWidth()
            .clip(shape)
            .background(if (focused) Acc.Surface else Acc.FieldBg)
            .border(
                if (focused) 1.5.dp else 1.dp,
                when {
                    focused -> Acc.Brand.copy(alpha = 0.55f)
                    value.isNotEmpty() -> Acc.Brand.copy(alpha = 0.16f)
                    else -> Acc.Border.copy(alpha = 0.85f)
                },
                shape,
            )
            .padding(start = 15.dp, end = 11.dp, top = 13.dp, bottom = 9.dp),
    ) {
        BasicTextField(
            value = value,
            onValueChange = { if (it.length <= maxLength) onChange(it) },
            interactionSource = interaction,
            textStyle = TextStyle(fontSize = 14.sp, lineHeight = 22.sp, color = Acc.Ink),
            cursorBrush = SolidColor(Acc.Brand),
            keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Text, imeAction = ImeAction.Default),
            modifier = Modifier.fillMaxWidth().heightIn(min = minHeight.dp, max = maxHeight.dp),
            decorationBox = { inner ->
                Box {
                    if (value.isEmpty()) {
                        Text(placeholder, fontSize = 14.sp, lineHeight = 22.sp, color = Acc.Muted2)
                    }
                    inner()
                }
            },
        )
        Spacer(Modifier.height(4.dp))
        Row(verticalAlignment = Alignment.CenterVertically) {
            // 空内容时不显示计数，省得一行灰字压着留白
            if (value.isNotEmpty() || sending) {
                Text(
                    value.length.toString() + "/" + maxLength,
                    fontSize = 10.5.sp,
                    color = if (value.length >= maxLength) Acc.Danger else Acc.Muted2,
                )
            }
            Spacer(Modifier.weight(1f))
            if (!showSend) return@Row
            val sendBrush = if (canSend) Acc.brandGradient
            else Brush.linearGradient(listOf(Acc.Muted2.copy(alpha = 0.26f), Acc.Muted2.copy(alpha = 0.26f)))
            Row(
                Modifier
                    .clip(RoundedCornerShape(50))
                    .background(sendBrush)
                    .clickable(enabled = canSend) { onSend() }
                    .padding(horizontal = 19.dp, vertical = 9.dp),
                verticalAlignment = Alignment.CenterVertically,
            ) {
                if (sending) {
                    CircularProgressIndicator(
                        Modifier.size(12.dp),
                        strokeWidth = 1.5.dp,
                        color = Color.White,
                    )
                    Spacer(Modifier.width(6.dp))
                }
                Text(
                    if (sending) "发送中" else sendLabel,
                    fontSize = 13.sp,
                    fontWeight = FontWeight.SemiBold,
                    color = Color.White,
                )
            }
        }
    }
}

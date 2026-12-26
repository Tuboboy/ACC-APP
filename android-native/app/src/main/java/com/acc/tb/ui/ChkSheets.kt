package com.acc.tb.ui

import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.Divider
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.ui.window.Dialog
import androidx.compose.ui.window.DialogProperties
import com.acc.tb.chk.ChkCenter
import com.acc.tb.chk.ChkNum
import com.acc.tb.data.AccCat
import com.acc.tb.data.FileStore
import androidx.compose.ui.platform.LocalContext

/**
 * 参数修改弹层（对齐 iOS ChkParamsSheet）：
 * 弹窗里改的只是草稿，点「重新核查」才写回生效；直接关掉不改动参数。
 */
@Composable
fun ParamsSheet(onDismiss: () -> Unit, onRerun: () -> Unit) {
    var dAmt by remember { mutableStateOf(ChkCenter.amt) }
    var dFee by remember { mutableStateOf(ChkCenter.fee) }
    var dBasic by remember { mutableStateOf(ChkCenter.basic) }
    var dCut by remember { mutableStateOf(ChkCenter.cut) }
    var dDisc by remember { mutableStateOf(ChkCenter.disc) }
    var dMin by remember { mutableStateOf(ChkCenter.minFee) }

    // 最低收费预演：改草稿时即时看到「基数×折扣＝下限」，不落到生效参数里
    val preview = run {
        val v = ChkNum.raw(dMin)
        if (v == null) {
            ""
        } else {
            val base = maxOf(0.0, v)
            if (base <= 0) {
                "预演：未设最低收费（填 0），按公式测算"
            } else {
                val dv = (ChkNum.raw(dDisc) ?: ChkNum.raw(ChkCenter.disc))?.let { raw ->
                    if (dDisc.contains("%") || raw > 1) raw / 100 else raw
                } ?: if (ChkCenter.region == "wuhan") 0.9 else 0.868
                "预演：${ChkNum.fee(base)}×${ChkNum.pct(dv)}＝${ChkNum.money(base * dv)} 元"
            }
        }
    }

    AccSheetHost(onDismiss = onDismiss, grabber = true, cardColor = Color(0xFFF7FAFF)) {
        val close = sheetClose()
        Box(Modifier.fillMaxWidth(), contentAlignment = Alignment.BottomCenter) {
            Column(
                Modifier
                    .fillMaxWidth(),
            ) {
                // 头部
                Row(Modifier.padding(start = 18.dp, end = 18.dp, top = 18.dp, bottom = 14.dp), verticalAlignment = Alignment.CenterVertically) {
                    Box(
                        Modifier
                            .size(40.dp)
                            .clip(RoundedCornerShape(13.dp))
                            .background(Acc.brandGradient),
                        contentAlignment = Alignment.Center,
                    ) {
                        Text("◉", fontSize = 17.sp, fontWeight = FontWeight.Bold, color = Color.White)
                    }
                    Spacer(Modifier.width(12.dp))
                    Column(Modifier.weight(1f)) {
                        Text("参数修改", fontSize = 20.sp, fontWeight = FontWeight.Bold, color = Acc.Ink)
                        Text(
                            if (ChkCenter.lastFiles.isNotEmpty()) "改完点「重新核查」按新参数重跑上一份表" else "改完点「重新核查」才生效，直接关闭不改动参数",
                            fontSize = 11.sp,
                            color = Acc.Muted,
                        )
                    }
                }

                Column(
                    Modifier
                        .weight(1f, fill = false)
                        .verticalScroll(rememberScrollState())
                        .padding(horizontal = 18.dp),
                    verticalArrangement = Arrangement.spacedBy(14.dp),
                ) {
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        Text("计算参数", fontSize = 13.sp, fontWeight = FontWeight.SemiBold, color = Acc.Ink)
                        Spacer(Modifier.weight(1f))
                        Text(
                            "6 项",
                            fontSize = 10.sp,
                            fontWeight = FontWeight.Medium,
                            color = Acc.Muted,
                            modifier = Modifier
                                .clip(RoundedCornerShape(50))
                                .background(Acc.Brand.copy(alpha = 0.10f))
                                .padding(horizontal = 8.dp, vertical = 3.dp),
                        )
                    }

                    Column(
                        Modifier
                            .fillMaxWidth()
                            .clip(RoundedCornerShape(20.dp))
                            .background(Color.White.copy(alpha = 0.92f))
                            .padding(horizontal = 14.dp),
                    ) {
                        ParamRow("金额容差（元）", "默认 0", dAmt) { dAmt = it }
                        RowDivider()
                        ParamRow("审计费容差（元）", "默认 0.02", dFee) { dFee = it }
                        RowDivider()
                        ParamRow("基本费率", "0.4% 或 0.004", dBasic) { dBasic = it }
                        RowDivider()
                        ParamRow("审减费率", "6% 或 0.06", dCut) { dCut = it }
                        RowDivider()
                        ParamRow("收费折扣", "切层级会重置为该档默认值", dDisc) { dDisc = it }
                        RowDivider()
                        ParamRow("审计费最低收费（元）", "折扣前基数，填 0 不设下限", dMin) { dMin = it }
                        if (preview.isNotEmpty()) {
                            RowDivider()
                            Text(
                                preview,
                                fontSize = 11.sp,
                                color = Acc.Muted,
                                modifier = Modifier.fillMaxWidth().padding(vertical = 8.dp),
                            )
                        }
                    }

                    Row(
                        Modifier
                            .fillMaxWidth()
                            .clip(RoundedCornerShape(14.dp))
                            .background(Acc.Brand.copy(alpha = 0.06f))
                            .padding(12.dp),
                    ) {
                        Text("ⓘ", fontSize = 12.sp, color = Acc.Brand.copy(alpha = 0.75f))
                        Spacer(Modifier.width(9.dp))
                        Text(
                            "金额容差默认 0，审计费容差默认 0.02 元；费率支持带百分号（6%）或小数（0.06）两种写法。" +
                                "切层级会把折扣重置为该档默认值。最低收费为折扣前基数，实际下限＝该值×收费折扣；填 0 不设最低收费。",
                            fontSize = 11.sp,
                            color = Acc.Muted,
                            lineHeight = 17.sp,
                        )
                    }
                }

                // 底部
                Column {
                    Divider(color = Acc.Border.copy(alpha = 0.35f))
                    Box(Modifier.fillMaxWidth().padding(top = 14.dp, bottom = 16.dp), contentAlignment = Alignment.Center) {
                        Box(
                            Modifier
                                .width(190.dp)
                                .height(46.dp)
                                .clip(RoundedCornerShape(50))
                                .background(Acc.buttonGradient)
                                .clickable {
                                    ChkCenter.commitParams(dAmt, dFee, dBasic, dCut, dDisc, dMin)
                                    ChkCenter.toast = "参数已生效"
                                    onRerun()
                                },
                            contentAlignment = Alignment.Center,
                        ) {
                            Text("重新核查", fontSize = 15.sp, fontWeight = FontWeight.SemiBold, color = Color.White)
                        }
                    }
                }
            }
        }
    }
}

@Composable
private fun ParamRow(title: String, hint: String, value: String, onChange: (String) -> Unit) {
    Row(
        Modifier.fillMaxWidth().padding(vertical = 10.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Column(Modifier.weight(1f)) {
            Text(title, fontSize = 13.sp, fontWeight = FontWeight.Medium, color = Acc.Ink)
            Text(hint, fontSize = 10.sp, color = Acc.Muted, maxLines = 1, overflow = TextOverflow.Ellipsis)
        }
        Spacer(Modifier.width(8.dp))
        AccInput(
            value = value,
            onChange = onChange,
            modifier = Modifier.width(118.dp),
            numericDecimal = true,
            align = TextAlign.End,
            height = 34,
        )
    }
}

@Composable
private fun RowDivider() {
    Divider(color = Acc.Border.copy(alpha = 0.4f))
}

/**
 * 「从文件管理 · 附表」选表（对齐 iOS AnnexSheet）：列出本机已保存的附表原件，点一份即核查。
 */
@Composable
fun AnnexPickSheet(onDismiss: () -> Unit, onPick: (List<Pair<String, ByteArray>>) -> Unit) {
    val ctx = LocalContext.current
    val files = remember { FileStore.list(ctx, AccCat.Annex) }
    var sel by remember { mutableStateOf<Set<String>>(emptySet()) }

    AccSheetHost(onDismiss = onDismiss, grabber = true, cardColor = Color(0xFFF7FAFF)) {
        val close = sheetClose()
        Box(Modifier.fillMaxWidth(), contentAlignment = Alignment.BottomCenter) {
            Column(
                Modifier
                    .fillMaxWidth(),
            ) {
                Row(Modifier.padding(18.dp), verticalAlignment = Alignment.CenterVertically) {
                    Box(
                        Modifier
                            .size(40.dp)
                            .clip(RoundedCornerShape(13.dp))
                            .background(Acc.brandGradient),
                        contentAlignment = Alignment.Center,
                    ) {
                        Text("▣", fontSize = 17.sp, fontWeight = FontWeight.Bold, color = Color.White)
                    }
                    Spacer(Modifier.width(12.dp))
                    Column(Modifier.weight(1f)) {
                        Text("从文件管理选表", fontSize = 20.sp, fontWeight = FontWeight.Bold, color = Acc.Ink)
                        Text("已保存 ${files.size} 份附表原件，勾选后直接核查", fontSize = 11.sp, color = Acc.Muted)
                    }
                }
                if (files.isEmpty()) {
                    Text(
                        "「文件管理 · 附表」里还没有原件，先用上面的「选择附表核查」选一份，成功后会自动存到这里",
                        fontSize = 12.sp,
                        color = Acc.Muted,
                        modifier = Modifier.padding(horizontal = 18.dp, vertical = 20.dp),
                    )
                } else {
                    Column(
                        Modifier
                            .height(360.dp)
                            .verticalScroll(rememberScrollState())
                            .padding(horizontal = 14.dp),
                    ) {
                        files.forEach { f ->
                            val on = sel.contains(f.name)
                            Row(
                                Modifier
                                    .fillMaxWidth()
                                    .clip(RoundedCornerShape(14.dp))
                                    .clickable { sel = if (on) sel - f.name else sel + f.name }
                                    .padding(horizontal = 8.dp, vertical = 10.dp),
                                verticalAlignment = Alignment.CenterVertically,
                            ) {
                                Text(
                                    if (on) "◉" else "○",
                                    fontSize = 16.sp,
                                    color = if (on) Acc.Brand else Acc.Muted2,
                                )
                                Spacer(Modifier.width(10.dp))
                                Column(Modifier.weight(1f)) {
                                    Text(
                                        f.name,
                                        fontSize = 13.sp,
                                        color = Acc.Ink,
                                        maxLines = 1,
                                        overflow = TextOverflow.Ellipsis,
                                    )
                                    Text(
                                        "${f.sizeText} · ${f.dateText}",
                                        fontSize = 10.sp,
                                        color = Acc.Muted,
                                    )
                                }
                            }
                        }
                    }
                }
                Divider(color = Acc.Border.copy(alpha = 0.35f))
                Row(
                    Modifier.fillMaxWidth().padding(14.dp),
                    horizontalArrangement = Arrangement.spacedBy(10.dp),
                ) {
                    Box(
                        Modifier
                            .weight(1f)
                            .height(44.dp)
                            .clip(RoundedCornerShape(14.dp))
                            .background(Color.White)
                            .clickable { close() },
                        contentAlignment = Alignment.Center,
                    ) {
                        Text("取消", fontSize = 14.sp, color = Acc.Muted)
                    }
                    Box(
                        Modifier
                            .weight(1f)
                            .height(44.dp)
                            .clip(RoundedCornerShape(14.dp))
                            .background(if (sel.isEmpty()) androidx.compose.ui.graphics.Brush.linearGradient(listOf(Acc.Brand.copy(alpha = 0.35f), Acc.Brand.copy(alpha = 0.35f))) else Acc.brandGradient)
                            .clickable(enabled = sel.isNotEmpty()) {
                                val picked = files.filter { sel.contains(it.name) }.mapNotNull { f ->
                                    val bytes = FileStore.read(ctx, f) ?: return@mapNotNull null
                                    f.name to bytes
                                }
                                if (picked.isNotEmpty()) {
                                    ChkCenter.notePick(picked.map { it.first })
                                    onPick(picked)
                                }
                            },
                        contentAlignment = Alignment.Center,
                    ) {
                        Text("核查已选 ${sel.size} 份", fontSize = 14.sp, fontWeight = FontWeight.SemiBold, color = Color.White)
                    }
                }
            }
        }
    }
}

/** 记录详情（对齐 iOS HistDetailView）：判定结果 / 风险提示 / 表级问题 / 问题清单 */
@Composable
fun HistDetailSheet(title: String, detail: ChkCenter.Detail, onDismiss: () -> Unit) {
    AccSheetHost(onDismiss = onDismiss, grabber = true, cardColor = Color(0xFFF7FAFF)) {
        val close = sheetClose()
        Box(Modifier.fillMaxWidth(), contentAlignment = Alignment.BottomCenter) {
            Column(
                Modifier
                    .fillMaxWidth()
                    .height(640.dp),
            ) {
                Row(Modifier.padding(18.dp), verticalAlignment = Alignment.CenterVertically) {
                    Column(Modifier.weight(1f)) {
                        Text(title, fontSize = 18.sp, fontWeight = FontWeight.Bold, color = Acc.Ink, maxLines = 2, overflow = TextOverflow.Ellipsis)
                        Text("核查记录详情", fontSize = 11.sp, color = Acc.Muted)
                    }
                    Text(
                        "关闭",
                        fontSize = 13.sp,
                        color = Acc.Brand,
                        modifier = Modifier.clip(RoundedCornerShape(50)).clickable { close() }.padding(horizontal = 10.dp, vertical = 6.dp),
                    )
                }
                Column(
                    Modifier.weight(1f).verticalScroll(rememberScrollState()).padding(horizontal = 16.dp),
                    verticalArrangement = Arrangement.spacedBy(12.dp),
                ) {
                    if (detail.groups.isNotEmpty()) {
                        DetailSection("判定结果") {
                            detail.groups.forEach { g ->
                                Row(Modifier.fillMaxWidth().padding(vertical = 4.dp)) {
                                    Text("${g.id}. ${g.name}", fontSize = 13.sp, color = Acc.Ink)
                                    Spacer(Modifier.weight(1f))
                                    Text(
                                        if (g.fail > 0) "${g.fail}/${g.total} 不通过" else "全部通过",
                                        fontSize = 11.sp,
                                        fontWeight = FontWeight.Medium,
                                        color = if (g.fail > 0) Color(0xFFD33A3A) else Color(0xFF1F9D55),
                                    )
                                }
                            }
                        }
                    }
                    if (detail.risks.isNotEmpty()) {
                        DetailSection("风险提示") {
                            detail.risks.forEach {
                                Text(it.text, fontSize = 12.sp, color = Acc.Muted, lineHeight = 17.sp, modifier = Modifier.padding(vertical = 2.dp))
                            }
                        }
                    }
                    if (detail.issues.isNotEmpty()) {
                        DetailSection("表级问题") {
                            detail.issues.forEach {
                                Column(Modifier.padding(vertical = 3.dp)) {
                                    Text("${it.sheet} · ${it.type}", fontSize = 12.sp, fontWeight = FontWeight.Medium, color = Acc.Ink)
                                    Text(it.detail, fontSize = 11.sp, color = Acc.Muted, lineHeight = 16.sp)
                                }
                            }
                        }
                    }
                    DetailSection("问题清单（${detail.probsTotal}）") {
                        detail.probs.forEach { p ->
                            Column(Modifier.padding(vertical = 4.dp)) {
                                Row(verticalAlignment = Alignment.CenterVertically) {
                                    Text(p.groupName, fontSize = 10.sp, fontWeight = FontWeight.Medium, color = Color(0xFFD33A3A))
                                    if (p.code.isNotEmpty()) {
                                        Spacer(Modifier.width(6.dp))
                                        Text(p.code, fontSize = 10.sp, fontFamily = FontFamily.Monospace, color = Acc.Muted)
                                    }
                                }
                                Text(p.item, fontSize = 13.sp, fontWeight = FontWeight.Medium, color = Acc.Ink)
                                if (p.detail.isNotEmpty()) {
                                    Text(p.detail, fontSize = 11.sp, color = Acc.Muted, lineHeight = 16.sp)
                                }
                            }
                        }
                        if (detail.probs.size < detail.probsTotal) {
                            Text(
                                "仅显示前 ${detail.probs.size} 项，完整内容请导出 Word",
                                fontSize = 11.sp,
                                color = Acc.Muted2,
                            )
                        }
                    }
                    Spacer(Modifier.height(16.dp))
                }
            }
        }
    }
}

@Composable
private fun DetailSection(title: String, content: @Composable () -> Unit) {
    Column(
        Modifier
            .fillMaxWidth()
            .clip(RoundedCornerShape(16.dp))
            .background(Color.White.copy(alpha = 0.86f))
            .padding(14.dp),
        verticalArrangement = Arrangement.spacedBy(4.dp),
    ) {
        Text(title, fontSize = 13.sp, fontWeight = FontWeight.SemiBold, color = Acc.Ink)
        content()
    }
}

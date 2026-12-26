package com.acc.tb.ui

import android.content.Context
import android.widget.Toast
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.interaction.collectIsFocusedAsState
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.ArrowBack
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.Divider
import androidx.compose.material3.Icon
import androidx.compose.material3.LinearProgressIndicator
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Switch
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.acc.tb.chk.ChkEngine
import com.acc.tb.data.AccCat
import com.acc.tb.data.FileStore
import com.acc.tb.rep.Annex
import com.acc.tb.rep.DocxWrite
import com.acc.tb.rep.RepData
import com.acc.tb.rep.RepPrefs
import com.acc.tb.rep.RepServer
import com.acc.tb.rep.ReportAnnex
import com.acc.tb.rep.ReportDoc
import com.acc.tb.rep.ReportPack
import com.acc.tb.rep.RepGuess
import com.acc.tb.rep.collectRep
import com.acc.tb.rep.scaleText
import com.acc.tb.rep.ZipWrite
import com.acc.tb.web.ChkStore
import com.acc.tb.web.WebSession
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.suspendCancellableCoroutine
import kotlinx.coroutines.withContext
import org.json.JSONObject
import java.text.SimpleDateFormat
import java.util.Calendar
import java.util.Date
import java.util.Locale
import kotlin.coroutines.resume

/** 表单状态（对齐 iOS ReportFormModel） */
class RepForm(val ctx: Context, val session: WebSession, val user: String, val scope: CoroutineScope) {

    var sourceName by mutableStateOf("")
    var repSource by mutableStateOf("")
    var data: RepData? by mutableStateOf(null)
        private set
    var annexes: List<Annex> = emptyList()
        private set
    var busy by mutableStateOf(false)
    var err by mutableStateOf("")
    var base = ""

    var noYear by mutableStateOf(SimpleDateFormat("yyyy", Locale.US).format(Date()))
    var noSeq by mutableStateOf("")
    var dateText by mutableStateOf(ReportPack.todayISO())

    var owner by mutableStateOf("国网湖北省电力有限公司")
    var agent by mutableStateOf("")
    var invest by mutableStateOf("")
    var place by mutableStateOf("")
    var type by mutableStateOf("配网")
    var scaleText by mutableStateOf("")
    var quota by mutableStateOf(ReportDoc.defaultQuota)

    var pyY by mutableStateOf(""); var pyM by mutableStateOf(""); var pyD by mutableStateOf("")
    var pjY by mutableStateOf(""); var pjM by mutableStateOf(""); var pjD by mutableStateOf("")
    var wyY by mutableStateOf(""); var wyM by mutableStateOf(""); var wyD by mutableStateOf("")
    var wdY by mutableStateOf(""); var wdM by mutableStateOf(""); var wdD by mutableStateOf("")

    var why by mutableStateOf(mapOf<String, String>())

    var packRecv by mutableStateOf(false)
    var packBack by mutableStateOf(false)
    var packT1 by mutableStateOf(false)
    var packT2 by mutableStateOf(false)
    var packT3 by mutableStateOf(false)
    var packQr by mutableStateOf(false)
    var packRv by mutableStateOf(false)
    var packOs by mutableStateOf(false)
    var rvD1 by mutableStateOf("")
    var rvD2 by mutableStateOf("")
    var rvWho by mutableStateOf("")
    var t2Finders by mutableStateOf("")
    var t3Manager by mutableStateOf("")
    var t1Owner by mutableStateOf("")
    var t1City by mutableStateOf("")
    var t1County by mutableStateOf("")
    var tel by mutableStateOf("")

    var steps by mutableStateOf(listOf<String>())
        private set
    var stepIndex by mutableStateOf(0)
        private set
    var stepTotal by mutableStateOf(0)
        private set

    var planMap: MutableMap<String, Double> = LinkedHashMap()
        private set
    var planName by mutableStateOf("")
        private set
    var planNote by mutableStateOf("")
        private set
    var planErr by mutableStateOf("")
    var planBusy by mutableStateOf(false)
        private set

    var drafts by mutableStateOf(listOf<RepPrefs.Draft>())
        private set
    var draftId by mutableStateOf("")
        private set
    var draftNote by mutableStateOf("")
    var draftBusy by mutableStateOf(false)
        private set
    var whyDefaults by mutableStateOf(mapOf<String, String>())

    var srcBytes: ByteArray? = null
        private set
    private var last = RepPrefs.Last()
    private var quotaAuto = true
    private var unitsAuto = Pair("", "")

    val progressRatio: Float
        get() = if (stepTotal <= 0) 0f else (stepIndex.toFloat() / stepTotal).coerceAtMost(1f)

    fun push(s: String) {
        if (steps.lastOrNull() == s) return
        val list = steps.toMutableList()
        list.add(s)
        if (list.size > 8) steps = list.takeLast(8) else steps = list
    }

    fun step(s: String) {
        stepIndex = minOf(stepTotal, stepIndex + 1)
        push(s)
    }

    // MARK: 计算属性

    val seqText: String get() {
        val s = noSeq.trim()
        if (s.isEmpty()) return ""
        val n = s.toIntOrNull()
        return if (n != null && n >= 0 && s.length <= 3) String.format(Locale.US, "%03d", n) else s
    }

    val noText: String get() {
        val raw = noYear.trim()
        val y = if (raw.isEmpty()) SimpleDateFormat("yyyy", Locale.US).format(Date()) else raw
        val s = seqText
        if (s.isEmpty()) return ""
        return "鄂中达造咨字〔" + y + "〕第" + s + "号"
    }

    val periodText: String get() {
        val v = listOf(pyY, pyM, pyD, pjY, pjM, pjD).map { it.trim() }
        if (v.any { it.isEmpty() }) return ""
        return "开工 " + v[0] + "年" + v[1] + "月" + v[2] + "日，竣工 " + v[3] + "年" + v[4] + "月" + v[5] + "日"
    }

    val workText: String get() {
        val v = listOf(wyY, wyM, wyD, wdY, wdM, wdD).map { it.trim() }
        if (v.any { it.isEmpty() }) return ""
        return v[0] + "年" + v[1] + "月" + v[2] + "日至" + v[3] + "年" + v[4] + "月" + v[5] + "日"
    }

    val missing: List<String> get() {
        val out = ArrayList<String>()
        if (noText.isEmpty()) out.add(if (noSeq.isEmpty()) "报告号（「﹞第＿＿号」的序号必填）" else "报告号")
        if (dateText.isEmpty()) out.add("报告落款日期")
        if (owner.isEmpty()) out.add("建设单位")
        if (agent.isEmpty()) out.add("代建单位")
        if (invest.trim().isEmpty()) out.add("建设投资")
        if (place.isEmpty()) out.add("建设地点")
        if (type.isEmpty()) out.add("结构类型")
        if (periodText.isEmpty()) {
            out.add(
                if (listOf(pyY, pyM, pyD, pjY, pjM, pjD).all { it.isEmpty() }) "建设时间或期间"
                else "建设时间的年月日（需填全）"
            )
        }
        if (workText.isEmpty()) {
            out.add(
                if (listOf(wyY, wyM, wyD, wdY, wdM, wdD).all { it.isEmpty() }) "作业日期"
                else "作业日期的年月日（需填全）"
            )
        }
        if (packRv) {
            if (rvD1.trim().isEmpty()) out.add("项目安排时间")
            if (rvD2.trim().isEmpty()) out.add("预计复核时间")
        }
        return out
    }

    val packCount: Int
        get() = listOf(packRecv, packBack, packT1, packT2, packT3, packRv, packQr, packOs).count { it }

    val packAllOn: Boolean
        get() = packRecv && packBack && packT1 && packT2 && packT3 && packRv && packQr && packOs

    fun toggleAllPacks() {
        val on = !packAllOn
        packRecv = on; packBack = on; packT1 = on; packT2 = on; packT3 = on
        packRv = on; packQr = on; packOs = on
    }

    // MARK: 初始化 / 预填

    fun initPrefs() {
        val cal = Calendar.getInstance()
        val end = Date()
        val start = Calendar.getInstance().apply { time = end; add(Calendar.DAY_OF_MONTH, -12) }.time
        setWork(start, end)
        last = RepPrefs.loadLast(ctx, user)
        owner = last.owner.ifEmpty { "国网湖北省电力有限公司" }
        invest = last.invest
        place = last.place
        agent = last.agent.ifEmpty { "国网湖北省电力有限公司" }
        type = last.type.ifEmpty { "配网" }
        if (last.quota.isNotEmpty()) {
            quota = last.quota
            markQuotaManual()
        } else {
            val q = RepGuess.quota(type)
            quota = q.ifEmpty { ReportDoc.defaultQuota }
        }
        t3Manager = last.mgr
        t2Finders = last.finder
        t1Owner = last.t1Owner
        val f = SimpleDateFormat("yyyy-MM-dd", Locale.US)
        rvD1 = last.rvD1 ?: f.format(Date())
        rvD2 = last.rvD2 ?: f.format(Calendar.getInstance().apply { add(Calendar.DAY_OF_MONTH, 10) }.time)
        rvWho = last.rvWho ?: ""
        applyPeriod(last.period)
        whyDefaults = RepPrefs.loadWhyDefaults(ctx, user)
        refreshDrafts()
    }

    fun setWork(from: Date, to: Date) {
        val a = Calendar.getInstance().apply { time = from }
        val b = Calendar.getInstance().apply { time = to }
        wyY = a.get(Calendar.YEAR).toString(); wyM = (a.get(Calendar.MONTH) + 1).toString(); wyD = a.get(Calendar.DAY_OF_MONTH).toString()
        wdY = b.get(Calendar.YEAR).toString(); wdM = (b.get(Calendar.MONTH) + 1).toString(); wdD = b.get(Calendar.DAY_OF_MONTH).toString()
    }

    fun applyPeriod(text: String) {
        val m = Regex("开工\\s*(\\d+)\\s*年\\s*(\\d+)\\s*月\\s*(\\d+)\\s*日[，,]?\\s*竣工\\s*(\\d+)\\s*年\\s*(\\d+)\\s*月\\s*(\\d+)\\s*日")
            .find(text)?.groupValues ?: return
        if (m.size < 7) return
        pyY = m[1]; pyM = m[2]; pyD = m[3]
        pjY = m[4]; pjM = m[5]; pjD = m[6]
    }

    fun applyType() {
        if (!quotaAuto) return
        val q = RepGuess.quota(type)
        if (q.isNotEmpty()) quota = q
    }

    fun markQuotaManual() {
        quotaAuto = false
    }

    fun applyWhyDefaults(reasons: Map<String, Double>) {
        val out = HashMap(why)
        for ((kind, fallback) in ReportDoc.reasonKinds) {
            if ((reasons[kind] ?: 0.0) == 0.0) continue
            val keep = last.why[kind]
            if (!keep.isNullOrEmpty()) { out[kind] = keep; continue }
            val v = whyDefaults[kind]
            if (!v.isNullOrEmpty()) { out[kind] = v; continue }
            if (out[kind].isNullOrEmpty()) out[kind] = fallback
        }
        why = out
    }

    fun setWhy(kind: String, v: String) {
        val out = HashMap(why)
        out[kind] = v
        why = out
    }

    fun onTypeEdit(v: String) {
        type = v
        applyType()
    }

    fun onQuotaEdit(v: String) {
        quota = v
        markQuotaManual()
    }

    private fun syncUnits(force: Boolean) {
        val u = com.acc.tb.rep.RepArea.units(agent) ?: com.acc.tb.rep.RepArea.units(place)
        if (force || t1City.isEmpty() || t1City == unitsAuto.first) t1City = u?.second ?: ""
        if (force || t1County.isEmpty() || t1County == unitsAuto.second) t1County = u?.first ?: ""
        unitsAuto = Pair(t1City, t1County)
    }

    // MARK: 取数

    class Loaded(
        val rep: RepData,
        val fromServer: Boolean,
        val note: String,
        val annexes: List<Annex>,
        val scale: String,
        val typeGuess: String,
    )

    fun load(name: String, bytes: ByteArray) {
        busy = true
        err = ""
        srcBytes = bytes
        scope.launch {
            val outcome = withContext(Dispatchers.Default) {
                try {
                    val engine = ChkEngine()
                    engine.load(name, bytes)
                    val srv = try {
                        RepServer.fetch(engine)
                    } catch (e: Exception) {
                        null
                    }
                    val note = RepServer.lastNote
                    val d = srv ?: engine.collectRep()
                    Loaded(
                        rep = d,
                        fromServer = srv != null,
                        note = note,
                        annexes = ReportAnnex.build(engine, d),
                        scale = engine.scaleText(d.scale),
                        typeGuess = RepGuess.type(d.codes),
                    )
                } catch (e: Exception) {
                    err = e.message ?: e.toString()
                    null
                }
            }
            busy = false
            val ok = outcome ?: run {
                data = null
                if (err.isEmpty()) err = "附表读取失败"
                return@launch
            }
            val rep = ok.rep
            sourceName = name
            repSource = if (ok.fromServer) "报告数据：服务端口径"
            else if (ok.note.isEmpty()) "报告数据：本机口径（服务端未接入）" else ok.note
            data = rep
            annexes = ok.annexes
            scaleText = ok.scale
            if (ok.typeGuess.isNotEmpty()) {
                type = ok.typeGuess
                applyType()
            }
            val placeGuess = RepGuess.place(rep.names, rep.firstName)
            if (placeGuess.isNotEmpty()) place = placeGuess
            val agentGuess = RepGuess.agent(rep.names, rep.firstName)
            if (agentGuess.isNotEmpty()) agent = agentGuess
            if (place.isEmpty()) place = last.place
            if (agent.isEmpty()) agent = last.agent.ifEmpty { "国网湖北省电力有限公司" }
            if (type.isEmpty()) {
                type = last.type.ifEmpty { "配网" }
                applyType()
            }
            val sameType = last.type.isNotEmpty() && last.type == type
            if (sameType && last.quota.isNotEmpty()) {
                quota = last.quota
                markQuotaManual()
            } else {
                val q = RepGuess.quota(type)
                if (q.isNotEmpty()) quota = q
            }
            why = emptyMap()
            applyWhyDefaults(rep.reasons)
            syncUnits(true)
        }
    }

    fun clearSource() {
        data = null
        sourceName = ""
        repSource = ""
        srcBytes = null
    }

    fun loadPlan(name: String, bytes: ByteArray) {
        planBusy = true
        planErr = ""
        planNote = "正在解析《" + name + "》…"
        scope.launch {
            val (pd, msg) = withContext(Dispatchers.IO) { ReportPack.planParse(name, bytes) }
            planBusy = false
            if (pd == null) {
                planMap = LinkedHashMap()
                planName = ""; planNote = ""; planErr = msg
                return@launch
            }
            planMap = LinkedHashMap(pd.map)
            planName = pd.name
            planNote = pd.summary
            planErr = ""
        }
    }

    fun clearPlan() {
        planMap = LinkedHashMap()
        planName = ""
        planNote = ""
        planErr = ""
    }

    // MARK: 草稿

    fun refreshDrafts() {
        draftBusy = true
        scope.launch {
            drafts = withContext(Dispatchers.IO) { RepPrefs.listDrafts(ctx, user) }
            draftBusy = false
            if (draftId.isNotEmpty() && drafts.none { it.id == draftId }) draftId = ""
        }
    }

    private fun draftFields(): Map<String, String> = linkedMapOf(
        "rpNoYear" to noYear, "rpNoSeq" to noSeq, "rpDate" to dateText,
        "rpOwner" to owner, "rpAgent" to agent, "rpInvest" to invest, "rpPlace" to place,
        "rpType" to type, "rpScale" to scaleText, "rpQuota" to quota,
        "rpPyY" to pyY, "rpPyM" to pyM, "rpPyD" to pyD,
        "rpPjY" to pjY, "rpPjM" to pjM, "rpPjD" to pjD,
        "rpWyY" to wyY, "rpWyM" to wyM, "rpWyD" to wyD,
        "rpWdY" to wdY, "rpWdM" to wdM, "rpWdD" to wdD,
    )

    val draftSelectedLabel: String
        get() = drafts.firstOrNull { it.id == draftId }?.let { RepPrefs.draftLabel(it) } ?: "选择已保存的草稿…"

    fun saveDraft() {
        if (data == null) { draftNote = "先载入附表再存草稿"; return }
        draftBusy = true
        draftNote = "保存中…"
        val f = draftFields()
        val w = why
        scope.launch {
            val (rec, msg) = withContext(Dispatchers.IO) { RepPrefs.pushDraft(ctx, user, f, w) }
            draftBusy = false
            if (rec != null) {
                draftId = rec.id
                draftNote = "已存草稿（" + RepPrefs.draftLabel(rec) + "），每账号最多 3 份" + if (msg.isEmpty()) "" else "；$msg"
            } else {
                draftNote = "草稿保存失败" + if (msg.isEmpty()) "" else "：$msg"
            }
            refreshDrafts()
        }
    }

    fun updateDraft() {
        if (draftId.isEmpty()) return
        if (data == null) { draftNote = "先载入附表再更新草稿"; return }
        val id = draftId
        draftBusy = true
        draftNote = "更新中…"
        val f = draftFields()
        val w = why
        scope.launch {
            val (rec, msg) = withContext(Dispatchers.IO) { RepPrefs.pushDraft(ctx, user, f, w, id) }
            draftBusy = false
            if (rec != null) {
                draftId = rec.id
                draftNote = "已更新当前草稿（" + RepPrefs.draftLabel(rec) + "）" + if (msg.isEmpty()) "" else "；$msg"
            } else {
                draftNote = "草稿更新失败" + if (msg.isEmpty()) "" else "：$msg"
            }
            refreshDrafts()
        }
    }

    fun applyDraft(d: RepPrefs.Draft) {
        val f = d.fields
        f["rpNoYear"]?.let { noYear = it }
        f["rpNoSeq"]?.let { noSeq = it }
        f["rpDate"]?.let { dateText = it }
        f["rpOwner"]?.let { owner = it }
        f["rpAgent"]?.let { agent = it }
        f["rpInvest"]?.let { invest = it }
        f["rpPlace"]?.let { place = it }
        f["rpType"]?.let { type = it; markQuotaManual() }
        f["rpScale"]?.let { scaleText = it }
        f["rpQuota"]?.let { quota = it; markQuotaManual() }
        f["rpPyY"]?.let { pyY = it }; f["rpPyM"]?.let { pyM = it }; f["rpPyD"]?.let { pyD = it }
        f["rpPjY"]?.let { pjY = it }; f["rpPjM"]?.let { pjM = it }; f["rpPjD"]?.let { pjD = it }
        f["rpWyY"]?.let { wyY = it }; f["rpWyM"]?.let { wyM = it }; f["rpWyD"]?.let { wyD = it }
        f["rpWdY"]?.let { wdY = it }; f["rpWdM"]?.let { wdM = it }; f["rpWdD"]?.let { wdD = it }
        if (d.why.isNotEmpty()) why = HashMap(d.why)
        draftId = d.id
        draftNote = "已载入草稿（" + RepPrefs.draftLabel(d) + "）"
    }

    fun deleteSelectedDraft() {
        val id = draftId
        if (id.isEmpty()) return
        scope.launch {
            withContext(Dispatchers.IO) { RepPrefs.deleteDraft(ctx, user, id) }
            draftId = ""
            draftNote = "已删除该草稿"
            refreshDrafts()
        }
    }

    fun saveWhyDefaultsFromEditor(list: Map<String, String>) {
        val m = LinkedHashMap<String, String>()
        for ((kind, fallback) in ReportDoc.reasonKinds) {
            val v = list[kind]?.trim().orEmpty()
            m[kind] = v.ifEmpty { fallback }
        }
        whyDefaults = m
        scope.launch {
            val (ok, msg) = withContext(Dispatchers.IO) { RepPrefs.saveWhyDefaults(ctx, user, m) }
            var note = msg
            data?.let { dd ->
                last.why = HashMap()
                RepPrefs.saveLast(ctx, user, last)
                why = emptyMap()
                applyWhyDefaults(dd.reasons)
                val n = why.size
                if (n > 0) note += "；已填入弹窗 " + n + " 条审减原因"
            }
            draftNote = note
            toast(ctx, if (ok) "审减原因默认值已保存" else "已保存到本机")
        }
    }

    private fun rememberLast() {
        val v = last
        v.owner = owner.trim()
        v.agent = agent.trim()
        v.invest = invest.trim()
        v.place = place
        v.type = type
        v.quota = quota
        v.period = periodText
        v.why = HashMap(why)
        v.mgr = t3Manager
        v.finder = t2Finders
        v.t1Owner = t1Owner
        v.rvD1 = rvD1
        v.rvD2 = rvD2
        v.rvWho = rvWho
        RepPrefs.saveLast(ctx, user, v)
        last = v
    }

    // MARK: 生成

    private suspend fun ensureSid(): String {
        if (ReportPack.sid.isNotEmpty()) return ReportPack.sid
        val sid = suspendCancellableCoroutine { cont ->
            session.fetchSid { cont.resume(it) }
        }
        if (sid.isNotEmpty()) ReportPack.sid = sid
        ReportPack.sidProvider = { sid }
        return sid
    }

    /** 生成报告与勾选的配套文件；完成后回调（关闭生成页） */
    fun generate(onDone: () -> Unit) {
        val d = data
        if (d == null) {
            err = "先载入附表，报告的数据全部从附表里取"
            return
        }
        val miss = missing
        if (miss.isNotEmpty()) {
            err = miss.joinToString("") { "「" + it + "」" } + "还没填，这是必填项，填完再生成。"
            return
        }
        err = ""
        steps = emptyList()
        val hasAnnex = packT1 || packT2 || packT3 || packRv || packQr || packOs
        stepIndex = 0
        stepTotal = 1 + (if (packRecv) 1 else 0) + (if (packBack) 1 else 0) + (if (hasAnnex) 2 else 0) + 1
        val o = com.acc.tb.rep.RepOpts().apply {
            no = noText
            owner = this@RepForm.owner.trim()
            agent = this@RepForm.agent.trim()
            period = periodText
            invest = this@RepForm.invest.trim()
            place = this@RepForm.place.trim()
            type = this@RepForm.type.trim()
            scaleText = this@RepForm.scaleText
            work = workText
            quota = this@RepForm.quota
            dateText = this@RepForm.dateText
            this.why = this@RepForm.why
        }
        busy = true
        scope.launch {
            step("正在生成报告正文…")
            val title = ReportDoc.docTitle(d)
            val baseName = ReportPack.fileBase(o.no, title)
            base = baseName
            val made = ArrayList<String>()
            val fails = ArrayList<String>()
            val packItems = ArrayList<Pair<String, ByteArray>>()
            val repBytes = withContext(Dispatchers.Default) {
                runCatching { ReportDoc.build(d, o, annexes) }.getOrNull()
            }
            if (repBytes == null) {
                busy = false
                err = "报告正文生成失败"
                return@launch
            }
            val repFile = withContext(Dispatchers.IO) {
                FileStore.save(ctx, repBytes, baseName + ".docx", AccCat.Reports)
            }
            if (repFile == null) {
                busy = false
                err = "保存失败，请检查手机存储空间"
                return@launch
            }
            packItems.add(Pair(baseName + ".docx", repBytes))
            rememberLast()
            made.add("报告")
            push("报告正文已生成（" + FileStore.fmt(repBytes.size.toLong()) + "）")

            val unit = agent.trim().ifEmpty { owner }
            if (packRecv || packBack) {
                if (packRecv) {
                    step("正在生成审计报告接收函…")
                    val bytes = withContext(Dispatchers.IO) {
                        ReportPack.letter(ctx, "recv", title, unit, dateText, tel)
                    }
                    if (bytes != null && FileStore.save(ctx, bytes, baseName + "-审计报告接收函.docx", AccCat.Reports) != null) {
                        made.add("接收函")
                        packItems.add(Pair("审计报告接收函.docx", bytes))
                    } else {
                        fails.add(if (bytes == null) "接收函：模板读取失败" else "接收函：保存失败")
                    }
                }
                if (packBack) {
                    step("正在生成审计结果回执…")
                    val bytes = withContext(Dispatchers.IO) {
                        ReportPack.letter(ctx, "back", title, unit, dateText, tel)
                    }
                    if (bytes != null && FileStore.save(ctx, bytes, baseName + "-审计结果回执.docx", AccCat.Reports) != null) {
                        made.add("回执")
                        packItems.add(Pair("审计结果回执.docx", bytes))
                    } else {
                        fails.add(if (bytes == null) "回执：模板读取失败" else "回执：保存失败")
                    }
                }
            }

            val picks = ArrayList<Pair<String, String>>()
            if (packT1) picks.add(Pair("t1", "审减原因分析表"))
            if (packT2) picks.add(Pair("t2", "发现问题台账"))
            if (packT3) picks.add(Pair("t3", "三级复核表"))
            if (packRv) picks.add(Pair("rv", "结算复核申请表"))
            if (packQr) picks.add(Pair("qr", "建设工程造价确认表"))
            if (packOs) picks.add(Pair("os", "废旧物资回收估算表"))

            var planHit = 0
            var projCount = 0
            if (picks.isNotEmpty()) {
                val src = srcBytes
                if (src == null || src.isEmpty()) {
                    fails.add("三张表：没取到附表原件，请重新载入一次")
                } else {
                    step("正在读取附表原件…")
                    ensureSid()
                    val types = listOf("配网", "生产技改", "小型基建", "成本项目", "用户工程（新住配）")
                    val meta = JSONObject().apply {
                        put("filesOnly", 1)
                        put("reportNo", noText)
                        put("reportDate", dateText)
                        put("owner", t1Owner.trim())
                        put("manager", t3Manager.trim())
                        put("city", t1City.trim())
                        put("county", t1County.trim())
                        put("projType", if (types.contains(type)) type else "")
                        put("auditType", "")
                        put("finders", org.json.JSONArray(ReportPack.parseNames(t2Finders)))
                        put("arrangeDate", rvD1.trim())
                        put("reviewDate", rvD2.trim())
                        put("visitor", rvWho.trim())
                        put("planText", "")
                        put("planMap", if (packT2 && planMap.isNotEmpty()) JSONObject(planMap as Map<*, *>) else JSONObject())
                        put("descMap", JSONObject())
                    }
                    val srcName = sourceName
                    val (files, errs, hits) = withContext(Dispatchers.IO) {
                        runCatching {
                            ReportPack.threeTables(srcName, src, baseName, picks, meta) { t -> push(t) }
                        }.getOrNull() ?: Triple(emptyList(), listOf("附表生成失败"), Pair(0, 0))
                    }
                    planHit = hits.first
                    projCount = hits.second
                    step("附表已生成")
                    var qrMade = 0
                    var qrFail = 0
                    for (f in files) {
                        if (f.key == "qr") {
                            if (FileStore.save(ctx, f.data, f.name, AccCat.Reports) != null) {
                                qrMade++
                                packItems.add(Pair("建设工程确认表/" + ReportPack.stripBase(f.name, baseName), f.data))
                            } else {
                                qrFail++
                            }
                            continue
                        }
                        val tail = when (f.key) {
                            "rv" -> "结算复核申请表"
                            "os" -> "废旧物资回收估算表"
                            else -> f.name.replace(".xlsx", "").substringAfterLast("-").ifEmpty { "附表" }
                        }
                        if (FileStore.save(ctx, f.data, f.name, AccCat.Reports) != null) {
                            made.add(tail)
                            packItems.add(Pair(ReportPack.stripBase(f.name, baseName), f.data))
                        } else {
                            fails.add(tail + "：保存失败")
                        }
                    }
                    if (qrMade > 0) made.add("建设工程造价确认表 $qrMade 份")
                    if (qrFail > 0) fails.add("建设工程造价确认表：$qrFail 份保存失败")
                    fails.addAll(errs)
                }
            }

            var zipNote = ""
            if (packItems.size > 1) {
                step("正在打包配套文件…")
                val zip = withContext(Dispatchers.Default) {
                    runCatching { ZipWrite.build(packItems) }.getOrNull()
                }
                if (zip != null && FileStore.save(ctx, zip, baseName + ".zip", AccCat.Zips) != null) {
                    made.add("压缩包")
                    zipNote = "，配套文件已打包成 zip（" + FileStore.fmt(zip.size.toLong()) + "）"
                } else {
                    fails.add("压缩包：保存失败")
                }
            }

            stepIndex = stepTotal
            push(if (fails.isEmpty()) "生成完成" else "生成完成，有 ${fails.size} 项没成功")
            busy = false
            val note = if (packT2 && planMap.isNotEmpty() && fails.isEmpty() && picks.isNotEmpty()) {
                "（计划金额按编码匹配 $planHit/$projCount 个项目）"
            } else ""
            if (fails.isEmpty()) {
                toast(ctx, "已生成：" + made.joinToString("、") + "，已存到 文件管理 · 报告" + zipNote + note)
                onDone()
            } else {
                err = "已生成：" + made.joinToString("、") + "；未生成：" + fails.joinToString("；")
            }
        }
    }
}

private fun toast(ctx: Context, msg: String) {
    Toast.makeText(ctx, msg, Toast.LENGTH_LONG).show()
}

/** 一键生成报告页（对齐 iOS ReportGenView） */
@Composable
fun RepScreen(session: WebSession, user: String, onBack: () -> Unit) {
    val ctx = LocalContext.current
    val scope = rememberCoroutineScope()
    val form = remember { RepForm(ctx, session, user, scope).also { it.initPrefs() } }

    var hist by remember { mutableStateOf(listOf<ChkStore.HistRow>()) }
    var srcs by remember { mutableStateOf(listOf<ChkStore.SrcFile>()) }
    var histLoading by remember { mutableStateOf(false) }
    var srcLoading by remember { mutableStateOf(false) }
    var srcError by remember { mutableStateOf("") }
    var pickingLoadingTitle by remember { mutableStateOf("") }

    fun reload(retried: Boolean = false) {
        histLoading = true
        srcLoading = true
        srcError = ""
        var bridgeOk = true
        var waiting = 2
        fun done() {
            waiting -= 1
            if (waiting > 0) return
            histLoading = false
            srcLoading = false
            // 桥接函数不见了 = 会话过期被踢回登录页：自动补登后再取一遍，别直接报「未连接账号服务器」
            if (!bridgeOk && !retried) {
                session.notifySessionLost()
                android.os.Handler(android.os.Looper.getMainLooper()).postDelayed({ reload(true) }, 1800)
            } else if (!bridgeOk) {
                srcError = "登录状态已过期，正在重新连接，请稍后再进来一次"
            }
        }
        ChkStore.loadHistory(session) { rows, okBridge ->
            if (!okBridge) bridgeOk = false
            hist = rows
            done()
        }
        ChkStore.loadSrcFiles(session) { list, err, okBridge ->
            if (!okBridge) bridgeOk = false
            srcs = list
            if (err.isNotEmpty()) srcError = err
            done()
        }
    }

    androidx.compose.runtime.LaunchedEffect(Unit) { reload() }

    val candidates = remember(hist, srcs) {
        val out = ArrayList<Pair<ChkStore.HistRow, ChkStore.SrcFile>>()
        for (row in hist) {
            if (!row.pass || row.manOnly) continue
            val matches = srcs.filter { it.name == row.file }
            if (matches.isEmpty()) continue
            val best = matches.minByOrNull { Math.abs(it.ts - row.ts) } ?: continue
            out.add(Pair(row, best))
        }
        out
    }

    // 计划投资明细表
    val planLauncher = rememberLauncherForActivityResult(ActivityResultContracts.OpenDocument()) { uri ->
        if (uri == null) return@rememberLauncherForActivityResult
        val name = pickName(ctx, uri)
        val bytes = runCatching { ctx.contentResolver.openInputStream(uri)?.use { it.readBytes() } }.getOrNull()
        if (bytes == null) {
            form.planErr = "读不到《" + name + "》的内容"
            return@rememberLauncherForActivityResult
        }
        form.loadPlan(name, bytes)
    }

    var showWhyDefaults by remember { mutableStateOf(false) }
    var showDrafts by remember { mutableStateOf(false) }

    Box(Modifier.fillMaxSize()) {
        Column(Modifier.fillMaxSize()) {
            Row(
                Modifier.fillMaxWidth().padding(horizontal = 16.dp, vertical = 10.dp),
                verticalAlignment = Alignment.CenterVertically,
            ) {
                Text(
                    if (form.data == null) "还没有选记录" else "已选记录，可换一条",
                    fontSize = 11.sp,
                    color = Acc.Muted2,
                    modifier = Modifier.weight(1f),
                )
                if (form.data != null) {
                    Text(
                        "换一条",
                        fontSize = 12.sp,
                        color = Acc.Brand,
                        modifier = Modifier.clickable { form.clearSource() },
                    )
                }
            }

            LazyColumn(
                Modifier.fillMaxSize(),
                verticalArrangement = Arrangement.spacedBy(10.dp),
                contentPadding = androidx.compose.foundation.layout.PaddingValues(
                    start = 16.dp, end = 16.dp, top = 2.dp, bottom = 24.dp,
                ),
            ) {
                if (form.data == null) {
                    item {
                        SectionCard("选择核查记录（仅「通过」）") {
                            if (histLoading || srcLoading) {
                                Row(verticalAlignment = Alignment.CenterVertically) {
                                    CircularProgressIndicator(Modifier.size(16.dp), strokeWidth = 2.dp)
                                    Spacer(Modifier.width(8.dp))
                                    Text("正在读取服务器记录…", fontSize = 13.sp, color = Acc.Muted)
                                }
                            }
                            if (candidates.isEmpty() && !histLoading && !srcLoading) {
                                Text(
                                    when {
                                        hist.isEmpty() -> "还没有核查记录，先在「附表核查」里核查一份"
                                        hist.none { it.pass && !it.manOnly } -> "记录里没有「通过」的附表核查结果，先修正问题重新核查"
                                        else -> "「通过」的记录在服务器上没有附表原件（可能已删除或到期），无法生成"
                                    },
                                    fontSize = 13.sp, color = Acc.Muted, lineHeight = 19.sp,
                                )
                            }
                            candidates.forEach { (row, src) ->
                                Row(
                                    Modifier
                                        .fillMaxWidth()
                                        .clip(RoundedCornerShape(12.dp))
                                        .clickable {
                                            pickingLoadingTitle = src.name.ifEmpty { row.file }
                                            ChkStore.fetchSrc(session, src.id) { bytes ->
                                                if (bytes == null || bytes.isEmpty()) {
                                                    pickingLoadingTitle = ""
                                                    toast(ctx, "从服务器取附表原件失败，稍后重试或刷新列表")
                                                } else {
                                                    form.load(src.name.ifEmpty { row.file }, bytes)
                                                    pickingLoadingTitle = ""
                                                }
                                            }
                                        }
                                        .padding(vertical = 9.dp, horizontal = 4.dp),
                                    verticalAlignment = Alignment.CenterVertically,
                                ) {
                                    Column(Modifier.weight(1f)) {
                                        Text(row.displayName, fontSize = 13.sp, color = Acc.Ink, maxLines = 1, overflow = TextOverflow.Ellipsis)
                                        Text(
                                            "${row.timeText} · ${row.projTotal} 个项目 · 问题 ${row.probCount}",
                                            fontSize = 11.sp, color = Acc.Muted2,
                                        )
                                    }
                                    Text(row.verdict, fontSize = 11.sp, color = Acc.Ok, fontWeight = FontWeight.Medium)
                                }
                                Divider(color = Acc.Border.copy(alpha = 0.6f))
                            }
                            Text(
                                "列表里的附表原件存在服务器上，选一条就能直接取数生成，不用在手机上再找文件。",
                                fontSize = 11.sp, color = Acc.Muted2, lineHeight = 17.sp,
                            )
                            if (srcError.isNotEmpty()) {
                                Text(srcError, fontSize = 12.sp, color = Acc.Warn, lineHeight = 18.sp)
                            }
                            TextButton(onClick = { reload() }) { Text("刷新列表", fontSize = 13.sp) }
                        }
                    }
                } else {
                    item {
                        SectionCard("本次取数") {
                            Row(verticalAlignment = Alignment.CenterVertically) {
                                Column(Modifier.weight(1f)) {
                                    Text(form.sourceName, fontSize = 13.sp, color = Acc.Ink, maxLines = 1, overflow = TextOverflow.Ellipsis)
                                    if (form.repSource.isNotEmpty()) {
                                        Text(form.repSource, fontSize = 11.sp, color = Acc.Muted2)
                                    }
                                    Text("项目名称：" + (form.data?.firstName?.ifEmpty { "—" } ?: "—"), fontSize = 11.sp, color = Acc.Muted2)
                                }
                            }
                        }
                    }

                    item {
                        SectionCard("报告编号与落款") {
                            FlowRow(
                                horizontalArrangement = Arrangement.spacedBy(6.dp),
                                verticalArrangement = Arrangement.spacedBy(6.dp),
                                maxItemsInEachRow = 5,
                            ) {
                                Text("鄂中达造咨字〔", fontSize = 13.sp, color = Acc.Muted, modifier = Modifier.padding(top = 11.dp))
                                AccInput(form.noYear, { form.noYear = it }, "年", Modifier.width(78.dp), numeric = true, align = TextAlign.Center)
                                Text("〕第", fontSize = 13.sp, color = Acc.Muted, modifier = Modifier.padding(top = 11.dp))
                                AccInput(form.noSeq, { form.noSeq = it }, "序号", Modifier.width(88.dp), numeric = true, align = TextAlign.Center)
                                Text("号", fontSize = 13.sp, color = Acc.Muted, modifier = Modifier.padding(top = 11.dp))
                            }
                            SmallLabel("编号预览：" + form.noText.ifEmpty { "序号必填，不足三位自动补 0（63 → 063）" })
                            Field("落款日期", form.dateText, { form.dateText = it }, "2026-12-18")
                            Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                                Text(
                                    form.draftSelectedLabel,
                                    fontSize = 12.sp,
                                    color = Acc.Brand,
                                    maxLines = 1,
                                    overflow = TextOverflow.Ellipsis,
                                    modifier = Modifier.weight(1f).clickable { showDrafts = true },
                                )
                                if (form.draftBusy) CircularProgressIndicator(Modifier.size(14.dp), strokeWidth = 2.dp)
                                Text("${form.drafts.size}/3", fontSize = 11.sp, color = Acc.Muted2)
                            }
                            Row(horizontalArrangement = Arrangement.spacedBy(14.dp)) {
                                Text(
                                    "存为新草稿",
                                    fontSize = 12.sp,
                                    color = Acc.Brand,
                                    modifier = Modifier.clickable { if (!form.draftBusy) form.saveDraft() },
                                )
                                Text(
                                    "更新当前草稿",
                                    fontSize = 12.sp,
                                    color = if (form.draftId.isEmpty()) Acc.Muted2 else Acc.Brand,
                                    modifier = Modifier.clickable { if (form.draftId.isNotEmpty() && !form.draftBusy) form.updateDraft() },
                                )
                            }
                            if (form.draftNote.isNotEmpty()) SmallLabel(form.draftNote)
                        }
                    }

                    item {
                        SectionCard("关键要素") {
                            Field("建设单位", form.owner, { form.owner = it }, "国网湖北省电力有限公司…")
                            Field("代建单位", form.agent, { form.agent = it }, "国网湖北省电力有限公司××供电公司")
                            Field("概算投资", form.invest, { form.invest = it }, "万元", numeric = true, suffix = "万元")
                            Field("建设地点", form.place, { form.place = it }, "如：湖北省恩施州")
                            Field("结构类型", form.type, { form.onTypeEdit(it) }, "配网 / 生产技改 / 成本项目 / 小型基建 / 用户工程")
                            MultiField("附表规模", form.scaleText, { form.scaleText = it }, 2..5)
                        }
                    }

                    item {
                        SectionCard("建设时间") {
                            DateRow("开工", form.pyY, form.pyM, form.pyD, { form.pyY = it }, { form.pyM = it }, { form.pyD = it })
                            DateRow("竣工", form.pjY, form.pjM, form.pjD, { form.pjY = it }, { form.pjM = it }, { form.pjD = it })
                            SmallLabel(form.periodText.ifEmpty { "年月日填全才写进报告" })
                        }
                    }

                    item {
                        SectionCard("作业日期") {
                            DateRow("起始", form.wyY, form.wyM, form.wyD, { form.wyY = it }, { form.wyM = it }, { form.wyD = it })
                            DateRow("截止", form.wdY, form.wdM, form.wdD, { form.wdY = it }, { form.wdM = it }, { form.wdD = it })
                            SmallLabel(form.workText.ifEmpty { "年月日填全才写进报告" })
                        }
                    }

                    item {
                        SectionCard("编审依据") {
                            MultiField("定额与文件依据", form.quota, { form.onQuotaEdit(it) }, 2..6)
                            SmallLabel("规模从规模情况表自动生成；编审依据随结构类型自动切换，改过以后就不再跟着类型变。")
                        }
                    }

                    val reasons = form.data?.reasons ?: emptyMap()
                    if (reasons.isNotEmpty()) {
                        item {
                            SectionCard("审减原因（十六节用）") {
                                Row(verticalAlignment = Alignment.CenterVertically) {
                                    Text("按本账号默认值预填，可直接改", fontSize = 11.sp, color = Acc.Muted2, modifier = Modifier.weight(1f))
                                    Text("默认值设置", fontSize = 12.sp, color = Acc.Brand, modifier = Modifier.clickable { showWhyDefaults = true })
                                }
                                for ((kind, fallback) in ReportDoc.reasonKinds) {
                                    val amt = reasons[kind] ?: 0.0
                                    if (amt == 0.0) continue
                                    Column {
                                        Row(verticalAlignment = Alignment.CenterVertically) {
                                            Text(kind, fontSize = 12.sp, color = Acc.Ink, modifier = Modifier.weight(1f))
                                            Text(DocxWrite.money(amt) + " 元", fontSize = 11.sp, color = Acc.Muted2)
                                        }
                                        Field("", form.why[kind] ?: "", { form.setWhy(kind, it) }, "说明（默认：$fallback）")
                                    }
                                }
                                SmallLabel("报告里按“类别，如说明等，涉及内容调减含税 X 元”成句。")
                            }
                        }
                    }

                    item {
                        SectionCard("生成配套文件") {
                            Row(verticalAlignment = Alignment.CenterVertically) {
                                Text("正文之外的都算配套文件，勾选后与报告一起打包成 ZIP", fontSize = 11.sp, color = Acc.Muted2, modifier = Modifier.weight(1f))
                                Text(
                                    if (form.packAllOn) "清空" else "全选",
                                    fontSize = 12.sp, color = Acc.Brand,
                                    modifier = Modifier.clickable { form.toggleAllPacks() },
                                )
                            }
                            ToggleRow("审计报告接收函", "套业务模板，版式与原件一致", form.packRecv) { form.packRecv = it }
                            ToggleRow("审计结果回执", "套业务模板，版式与原件一致", form.packBack) { form.packBack = it }
                            Divider(color = Acc.Border)
                            SmallLabel("附表类")
                            ToggleRow("审减原因分析表", "服务器按附表原件生成", form.packT1) { form.packT1 = it }
                            if (form.packT1) {
                                Field("地市公司", form.t1City, { form.t1City = it }, "如：恩施")
                                Field("县公司", form.t1County, { form.t1County = it }, "如：宣恩")
                                Field("责任单位", form.t1Owner, { form.t1Owner = it }, "责任单位和人员（可空）")
                            }
                            ToggleRow("发现问题台账", "服务器按附表原件生成", form.packT2) { form.packT2 = it }
                            if (form.packT2) {
                                Field("发现人", form.t2Finders, { form.t2Finders = it }, "多个姓名用、分隔")
                                Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                                    Text("计划金额", fontSize = 12.sp, color = Acc.Muted2, modifier = Modifier.width(58.dp))
                                    Text(
                                        if (form.planMap.isNotEmpty()) "已载入 ${form.planMap.size} 个编码" else "未载入（留空）",
                                        fontSize = 12.sp, color = Acc.Ink, modifier = Modifier.weight(1f),
                                    )
                                    if (form.planBusy) CircularProgressIndicator(Modifier.size(14.dp), strokeWidth = 2.dp)
                                    if (form.planMap.isNotEmpty()) {
                                        Text("清除", fontSize = 12.sp, color = Acc.Brand, modifier = Modifier.clickable { form.clearPlan() })
                                    }
                                    Text(
                                        if (form.planMap.isNotEmpty()) "重选" else "选计划表",
                                        fontSize = 12.sp, color = Acc.Brand,
                                        modifier = Modifier.clickable {
                                            planLauncher.launch(
                                                arrayOf(
                                                    "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet",
                                                    "application/vnd.ms-excel",
                                                    "*/*",
                                                )
                                            )
                                        },
                                    )
                                }
                                if (form.planErr.isNotEmpty()) {
                                    Text("计划表载入失败：" + form.planErr, fontSize = 12.sp, color = Acc.Danger, lineHeight = 18.sp)
                                } else if (form.planName.isNotEmpty()) {
                                    SmallLabel(form.planName + "：" + form.planNote)
                                }
                            }
                            ToggleRow("三级复核表", "服务器按附表原件生成", form.packT3) { form.packT3 = it }
                            if (form.packT3) {
                                Field("项目经理", form.t3Manager, { form.t3Manager = it }, "复核表签字的项目经理")
                            }
                            ToggleRow("结算复核申请表", "按附表逐项目列示送审、初审、调整金额与比例", form.packRv) { form.packRv = it }
                            if (form.packRv) {
                                Field("安排时间", form.rvD1, { form.rvD1 = it }, "YYYY-MM-DD")
                                Field("复核时间", form.rvD2, { form.rvD2 = it }, "YYYY-MM-DD")
                                Field("访客人员", form.rvWho, { form.rvWho = it }, "例：张三（可空）")
                            }
                            ToggleRow("建设工程造价确认表", "按参建单位逐家生成：施工一家一张，监理、设计各一张", form.packQr) { form.packQr = it }
                            ToggleRow("废旧物资回收估算表", "附表只填了拆旧物资数量、没有金额，按参考单价逐条估算", form.packOs) { form.packOs = it }
                            if (form.packOs) {
                                SmallLabel("单价按物料描述匹配品类，再按单位（吨/台/千米）取价；估算值仅供核对，不作为结算与处置定价依据。")
                            }
                            if (form.packRecv) {
                                Field("联系电话", form.tel, { form.tel = it }, "接收函落款电话（可空）")
                            }
                        }
                    }

                    item {
                        SectionCard("生成") {
                            StatusLine(form)
                            Box(
                                Modifier
                                    .fillMaxWidth()
                                    .height(46.dp)
                                    .clip(RoundedCornerShape(13.dp))
                                    .then(if (form.busy) Modifier.background(Acc.Muted2) else Modifier.background(Acc.brandGradient))
                                    .clickable { if (!form.busy) form.generate { onBack() } },
                                contentAlignment = Alignment.Center,
                            ) {
                                Text(
                                    if (form.packCount == 0) "生成竣工结算审核报告（Word）"
                                    else "生成报告及 ${form.packCount} 份配套文件",
                                    color = Color.White, fontSize = 15.sp, fontWeight = FontWeight.SemiBold,
                                )
                            }
                        }
                    }
                }
            }
        }

        val loading = pickingLoadingTitle.isNotEmpty() || form.busy
        if (loading) {
            Box(
                Modifier.fillMaxSize().background(Color.Black.copy(alpha = 0.12f)),
                contentAlignment = Alignment.Center,
            ) {
                GenHud(
                    title = if (pickingLoadingTitle.isNotEmpty()) "正在载入核查记录" else "正在生成报告",
                    subtitle = if (pickingLoadingTitle.isNotEmpty()) pickingLoadingTitle else form.sourceName,
                    steps = if (pickingLoadingTitle.isNotEmpty()) emptyList() else form.steps,
                    progress = if (pickingLoadingTitle.isNotEmpty()) null else form.progressRatio,
                    stepIndex = form.stepIndex,
                    stepTotal = if (pickingLoadingTitle.isNotEmpty()) 0 else form.stepTotal,
                )
            }
        }
    }

    if (showWhyDefaults) {
        WhyDefaultsDialog(
            initial = form.whyDefaults,
            onDismiss = { showWhyDefaults = false },
            onSave = { m ->
                showWhyDefaults = false
                form.saveWhyDefaultsFromEditor(m)
            },
        )
    }

    if (showDrafts) {
        AccSheetDialog(
            onDismissRequest = { showDrafts = false },
            confirmButton = {},
            dismissButton = {
                TextButton(onClick = { showDrafts = false }) { Text("关闭", color = Acc.Muted) }
            },
            title = { Text("已保存的草稿", fontSize = 16.sp, color = Acc.Ink) },
            text = {
                Column {
                    if (form.drafts.isEmpty()) {
                        Text("还没有草稿", fontSize = 13.sp, color = Acc.Muted2)
                    }
                    form.drafts.forEach { d ->
                        Text(
                            RepPrefs.draftLabel(d),
                            fontSize = 13.sp,
                            color = if (d.id == form.draftId) Acc.Brand else Acc.Ink,
                            modifier = Modifier
                                .fillMaxWidth()
                                .clickable { form.applyDraft(d); showDrafts = false }
                                .padding(vertical = 10.dp),
                        )
                    }
                    if (form.drafts.isNotEmpty()) {
                        Divider(color = Acc.Border)
                        Text(
                            "删除选中的草稿",
                            fontSize = 13.sp,
                            color = Acc.Danger,
                            modifier = Modifier
                                .fillMaxWidth()
                                .clickable {
                                    form.deleteSelectedDraft()
                                    showDrafts = false
                                }
                                .padding(vertical = 10.dp),
                        )
                    }
                }
            },
        )
    }
}

@Composable
private fun StatusLine(form: RepForm) {
    val missing = form.missing
    val (iconColor, text, msg) = when {
        form.err.isNotEmpty() -> Triple(Acc.Danger, Acc.Danger, form.err)
        missing.isEmpty() -> Triple(Acc.Ok, Acc.Muted, "要素齐了，可以生成。")
        else -> Triple(Acc.Warn, Acc.Warn, "还缺：" + missing.joinToString("、"))
    }
    Row(verticalAlignment = Alignment.CenterVertically) {
        Box(Modifier.size(8.dp).clip(RoundedCornerShape(4.dp)).background(iconColor))
        Spacer(Modifier.width(8.dp))
        Text(msg, fontSize = 12.sp, color = text, lineHeight = 18.sp)
    }
}

@Composable
private fun SectionCard(title: String, content: @Composable () -> Unit) {
    GlassCard(Modifier.fillMaxWidth()) {
        Column(Modifier.padding(14.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
            Text(title, fontSize = 14.sp, fontWeight = FontWeight.SemiBold, color = Acc.Ink)
            content()
        }
    }
}

@Composable
private fun SmallLabel(text: String) {
    Text(text, fontSize = 11.sp, color = Acc.Muted2, lineHeight = 17.sp)
}

@Composable
private fun Field(
    label: String,
    value: String,
    onChange: (String) -> Unit,
    placeholder: String = "",
    numeric: Boolean = false,
    suffix: String = "",
) {
    Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(10.dp)) {
        if (label.isNotEmpty()) {
            Text(label, fontSize = 12.sp, color = Acc.Muted2, modifier = Modifier.width(64.dp))
        }
        AccInput(
            value = value,
            onChange = onChange,
            placeholder = placeholder,
            modifier = Modifier.weight(1f),
            numeric = numeric,
            numericDecimal = numeric,
            suffix = suffix,
        )
    }
}

@Composable
private fun MultiField(label: String, value: String, onChange: (String) -> Unit, lines: IntRange) {
    val interaction = remember { MutableInteractionSource() }
    val focused by interaction.collectIsFocusedAsState()
    Column(verticalArrangement = Arrangement.spacedBy(6.dp)) {
        if (label.isNotEmpty()) Text(label, fontSize = 12.sp, color = Acc.Muted2)
        Box(
            Modifier
                .fillMaxWidth()
                .heightIn(min = (lines.first * 20 + 18).dp)
                .clip(RoundedCornerShape(10.dp))
                .background(if (focused) Color.White else Color(0xFFF4F7FC))
                .border(1.dp, if (focused) Acc.Brand else Acc.Border, RoundedCornerShape(10.dp))
                .padding(horizontal = 12.dp, vertical = 11.dp),
        ) {
            BasicTextField(
                value = value,
                onValueChange = onChange,
                maxLines = lines.last,
                interactionSource = interaction,
                textStyle = TextStyle(fontSize = 13.sp, color = Acc.Ink, lineHeight = 20.sp),
                cursorBrush = SolidColor(Acc.Brand),
                modifier = Modifier.fillMaxWidth(),
            )
        }
    }
}

@Composable
private fun SmallField(value: String, onChange: (String) -> Unit, placeholder: String, width: Int, numeric: Boolean) {
    AccInput(
        value = value,
        onChange = onChange,
        placeholder = placeholder,
        modifier = Modifier.width(width.dp),
        numeric = numeric,
        align = TextAlign.Center,
    )
}

@Composable
private fun DateRow(
    label: String,
    y: String, m: String, d: String,
    onY: (String) -> Unit, onM: (String) -> Unit, onD: (String) -> Unit,
) {
    Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
        Text(label, fontSize = 12.sp, color = Acc.Muted2, modifier = Modifier.width(50.dp))
        SmallField(y, onY, "年", 66, true)
        Text("年", fontSize = 12.sp, color = Acc.Muted2)
        SmallField(m, onM, "月", 48, true)
        Text("月", fontSize = 12.sp, color = Acc.Muted2)
        SmallField(d, onD, "日", 48, true)
        Text("日", fontSize = 12.sp, color = Acc.Muted2)
    }
}

@Composable
private fun ToggleRow(title: String, sub: String, checked: Boolean, onChange: (Boolean) -> Unit) {
    Row(verticalAlignment = Alignment.CenterVertically) {
        Column(Modifier.weight(1f)) {
            Text(title, fontSize = 13.sp, color = Acc.Ink)
            Text(sub, fontSize = 11.sp, color = Acc.Muted2, lineHeight = 16.sp)
        }
        Switch(checked = checked, onCheckedChange = onChange)
    }
}

/** 生成过程浮窗（对齐 iOS GenHUD：步骤日志 + 第 n / 总步数） */
@Composable
fun GenHud(
    title: String,
    subtitle: String,
    steps: List<String>,
    progress: Float?,
    stepIndex: Int,
    stepTotal: Int,
) {
    Column(
        Modifier
            .width(300.dp)
            .clip(RoundedCornerShape(20.dp))
            .background(Color.White)
            .padding(16.dp),
        verticalArrangement = Arrangement.spacedBy(8.dp),
    ) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            CircularProgressIndicator(Modifier.size(16.dp), strokeWidth = 2.dp, color = Acc.Brand)
            Spacer(Modifier.width(9.dp))
            Column {
                Text(title, fontSize = 13.sp, fontWeight = FontWeight.SemiBold, color = Acc.Ink)
                if (subtitle.isNotEmpty()) {
                    Text(subtitle, fontSize = 10.5.sp, color = Acc.Muted2, maxLines = 1, overflow = TextOverflow.Ellipsis)
                }
            }
        }
        if (progress != null) {
            LinearProgressIndicator(
                progress = { progress },
                modifier = Modifier.fillMaxWidth().height(5.dp).clip(RoundedCornerShape(3.dp)),
                color = Acc.Brand,
                trackColor = Acc.Brand.copy(alpha = 0.12f),
            )
            Text("第 $stepIndex / $stepTotal 步", fontSize = 10.sp, color = Acc.Muted2)
        }
        if (steps.isNotEmpty()) {
            Column(
                Modifier.heightIn(max = 150.dp).verticalScroll(rememberScrollState()),
                verticalArrangement = Arrangement.spacedBy(3.dp),
            ) {
                steps.forEachIndexed { i, s ->
                    Text(
                        s,
                        fontSize = 11.sp,
                        color = if (i == steps.lastIndex) Acc.Ink else Acc.Muted2,
                        lineHeight = 16.sp,
                    )
                }
            }
        }
    }
}

/** 审减原因默认值（对齐 iOS WhyDefaultSheet） */
@Composable
private fun WhyDefaultsDialog(
    initial: Map<String, String>,
    onDismiss: () -> Unit,
    onSave: (Map<String, String>) -> Unit,
) {
    var values by remember { mutableStateOf(initial.toMutableMap()) }
    AccSheetDialog(
        onDismissRequest = onDismiss,
        confirmButton = {
            TextButton(onClick = { onSave(values) }) { Text("保存", color = Acc.Brand) }
        },
        dismissButton = {
            TextButton(onClick = onDismiss) { Text("取消", color = Acc.Muted) }
        },
        title = { Text("审减原因默认值", fontSize = 16.sp, color = Acc.Ink) },
        text = {
            Column(
                Modifier.heightIn(max = 420.dp).verticalScroll(rememberScrollState()),
                verticalArrangement = Arrangement.spacedBy(8.dp),
            ) {
                Text("按本账号保存，下次打开报告弹窗按这份内容预填。", fontSize = 11.sp, color = Acc.Muted2)
                for ((kind, fallback) in ReportDoc.reasonKinds) {
                    Column {
                        Text(kind, fontSize = 12.sp, color = Acc.Ink)
                        OutlinedTextField(
                            value = values[kind] ?: "",
                            onValueChange = { values[kind] = it },
                            modifier = Modifier.fillMaxWidth().heightIn(min = 56.dp),
                            shape = RoundedCornerShape(10.dp),
                            textStyle = androidx.compose.ui.text.TextStyle(fontSize = 12.sp, color = Acc.Ink),
                            placeholder = { Text(fallback, fontSize = 11.sp, color = Acc.Muted2) },
                            maxLines = 3,
                        )
                    }
                }
            }
        },
    )
}

/** SAF 选文件后取显示名 */
fun pickName(ctx: Context, uri: android.net.Uri): String {
    var name = "未命名.xlsx"
    runCatching {
        ctx.contentResolver.query(uri, null, null, null, null)?.use { cur ->
            val i = cur.getColumnIndex(android.provider.OpenableColumns.DISPLAY_NAME)
            if (i >= 0 && cur.moveToFirst()) name = cur.getString(i) ?: name
        }
    }
    return name
}

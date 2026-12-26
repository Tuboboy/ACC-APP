import Foundation

// 报告对拍用 CLI：读附表 → 生成报告 docx，供与 Android 端逐字节比对 word/document.xml
// 用法：/tmp/repcli <file.xlsx> <outDir>

let args = CommandLine.arguments
guard args.count >= 3 else {
    FileHandle.standardError.write("用法：repcli <file.xlsx> <outDir>\n".data(using: .utf8)!)
    exit(1)
}
let src = URL(fileURLWithPath: args[1])
let outDir = URL(fileURLWithPath: args[2])
try? FileManager.default.createDirectory(at: outDir, withIntermediateDirectories: true)

let bytes = [UInt8](try Data(contentsOf: src))
let engine = ChkEngine(cfg: ChkCfg())
_ = try engine.load(fileName: src.lastPathComponent, bytes: bytes)
let d = engine.collectRep()
let annexes = ReportAnnex.build(e: engine, rep: d)

var o = RepOpts()
o.no = ""
o.owner = "国网湖北省电力有限公司"
o.agent = "国网湖北省电力有限公司宣恩县供电公司"
o.period = "2025年1月至2025年12月"
o.invest = "1000"
o.place = "湖北宣恩"
o.type = "配网"
o.scaleText = engine.scaleText(d.scale)
o.work = "2026年12月1日至2026年12月20日"
o.quota = RepGuess.quota(for: "配网")
o.dateText = "2026-12-24"
o.company = ReportDoc.company
o.why = [:]

let docx = ReportDoc.build(d, o, annexes: annexes)
try docx.write(to: outDir.appendingPathComponent("report.docx"))

var s = ""
func f2(_ x: Double) -> String { String(format: "%.2f", x) }
s += "REP codes=\(d.codes.count) firstName=\(d.firstName) submit=\(f2(d.submit)) audit=\(f2(d.audit)) bear=\(f2(d.bear)) "
s += "designSubmit=\(f2(d.designSubmit)) supSubmit=\(f2(d.supSubmit)) submitAll=\(f2(d.submitAll)) auditAll=\(f2(d.auditAll)) "
s += "cutAll=\(f2(d.cutAll)) finalAll=\(f2(d.finalAll)) feeAll=\(f2(d.feeAll))\n"
s += "SCALE text=\(engine.scaleText(d.scale))\n"
s += "TITLE \(ReportDoc.docTitle(d))\n"
s += "ANNEX count=\(annexes.count)\n"
for a in annexes {
    s += "ANNEX \(a.title) landscape=\(a.landscape) blocks=\(a.blocks.count)\n"
}
for k in ["施工", "设计", "监理"] {
    let v = (d.parties[k] ?? []).joined(separator: "、")
    s += "PARTY \(k)=\(v)\n"
}
for (k, v) in d.reasons.sorted(by: { $0.key < $1.key }) {
    s += "REASON \(k)=\(v)\n"
}
print(s, terminator: "")

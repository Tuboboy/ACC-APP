import Foundation

// 对拍用 CLI（只在本机跑，不参与 App 打包）：
// 读一个 xlsx，输出规范化后的核查结果文本。与 Android 侧 com.acc.tb.chk.ChkCli 输出逐字节对齐。
//
// 编译：
//   swiftc -O native-ios/Sources/ChkEngine/*.swift scripts/chk-cli/main.swift -o /tmp/chkcli

func normDetail(_ s: String) -> String {
    guard let r = s.range(of: "：", options: .backwards) else {
        if !s.contains("、") { return s }
        return s.split(separator: "、").map(String.init).sorted().joined(separator: "、")
    }
    let head = String(s[..<r.upperBound])
    let tail = String(s[r.upperBound...])
    if !tail.contains("、") { return s }
    return head + tail.split(separator: "、").map(String.init).sorted().joined(separator: "、")
}

func render(_ r: ChkResult) -> String {
    var out = ""
    out += "FILE \(r.fileName)\n"
    let origin = r.origin.map { "\($0.verdict)|\($0.count)" } ?? "-"
    out += "SUMMARY projects=\(r.projects.count) probCount=\(r.probCount) failProjects=\(r.failProjects) "
    out += "itemsAll=\(r.itemsAll) itemsFailAll=\(r.itemsFailAll) pass=\(r.pass) origin=\(origin)\n"
    let issues = r.tableIssues.map { "\($0.sheet)|\($0.type)|\(normDetail($0.detail))" }.sorted()
    for i in issues { out += "ISSUE \(i)\n" }
    for p in r.projects {
        out += "PROJECT \(p.code)|\(p.name)|items=\(p.itemsTotal)/\(p.itemsFail)\n"
        for g in p.gstat.keys.sorted() {
            let st = p.gstat[g]!
            out += "STAT \(p.code) \(g) \(st.total)/\(st.fail)\n"
        }
        for pr in p.probs {
            out += "PROB \(p.code) \(pr.group)|\(pr.item)|\(normDetail(pr.detail))\n"
        }
    }
    let risks = r.risks.map { "\($0.type)|\(normDetail($0.text))" }.sorted()
    for k in risks { out += "RISK \(k)\n" }
    return out
}

let args = CommandLine.arguments
guard args.count > 1 else {
    FileHandle.standardError.write("用法：chkcli <file.xlsx>\n".data(using: .utf8)!)
    exit(2)
}
let url = URL(fileURLWithPath: args[1])
do {
    let data = try Data(contentsOf: url)
    let engine = ChkEngine()
    let res = try engine.load(fileName: url.lastPathComponent, bytes: [UInt8](data))
    print(render(res), terminator: "")
} catch {
    FileHandle.standardError.write("失败：\(error)\n".data(using: .utf8)!)
    exit(1)
}

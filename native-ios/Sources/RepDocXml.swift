import Foundation

// MARK: - 报告正文 docx（与网页端 v1.9.233 逐字节同版式）
//
// 网页端正文是在浏览器里拼 XML 再打包的：仿宋 14pt / 固定行距 28pt / 首行缩进 2 字 /
// A4 页边距 3.2cm 3.3cm / 封面用 8200 宽的隐形表格把事务所与日期压到页脚位 /
// 带 styles.xml + settings.xml + footer（第 X 页　共 Y 页）/ 标题按字符宽度手工折行。
// 这里按同样的规则生成，产出的 document.xml 与网页端一致。

enum RepDocXml {

    struct Para {
        var text: String
        /// title / center / right / 其它按正文
        var k: String = ""
        /// 0 = 不缩进；2 = 首行缩进 2 字
        var indent: Int = 2
        var pad: Int = 0

        init(_ text: String, k: String = "", indent: Int = 2, pad: Int = 0) {
            self.text = text
            self.k = k
            self.indent = indent
            self.pad = pad
        }
    }

    // MARK: 字符宽度（网页 C：中日韩/全角算 2）

    static func width(_ s: String) -> Int {
        var n = 0
        for ch in s {
            if let u = ch.unicodeScalars.first {
                let v = u.value
                let cjk = (0x4E00...0x9FA5).contains(v) || (0x3000...0x303F).contains(v) || (0xFF00...0xFFEF).contains(v)
                n += cjk ? 2 : 1
            } else {
                n += 1
            }
        }
        return n
    }

    /// 网页 P：括号短语整体不拆
    static func tokens(_ s: String) -> [String] {
        var out: [String] = []
        let chars = Array(s)
        var i = 0
        while i < chars.count {
            if chars[i] == "（" {
                var j = i + 1
                var len = 0
                var hit = -1
                while j < chars.count && len <= 40 && chars[j] != "\n" {
                    if chars[j] == "）" { hit = j; break }
                    len += 1
                    j += 1
                }
                if hit > 0 {
                    out.append(String(chars[i...hit]))
                    i = hit + 1
                    continue
                }
            }
            out.append(String(chars[i]))
            i += 1
        }
        return out
    }

    /// 网页 A：按宽度折行（括号短语不拆，必要时把前一个汉字挤到下一行）
    static func wrap(_ s: String, _ w: Int) -> String {
        let list = tokens(s)
        var out = ""
        var cur = 0
        for (i, tk) in list.enumerated() {
            let cw = width(tk)
            let isParen = tk.hasPrefix("（") && tk.hasSuffix("）") && tk != "（" && (tk.count <= 42)
            if isParen && cur > 0 && cur + cw > w {
                let prev = i > 0 ? list[i - 1] : ""
                let prevChars = Array(prev)
                let prevCJK = prevChars.count == 1 && prevCJKCheck(prevChars[0])
                if !prev.isEmpty && cur >= w - 2 && prevCJK {
                    out = String(out.dropLast(prev.count))
                    cur -= width(prev)
                    out += "\n"
                    cur = 0
                    out += prev
                    cur = width(prev)
                } else {
                    out += "\n"
                    cur = 0
                }
            }
            out += tk
            cur += cw
            if !isParen && cur > w { cur -= w }
        }
        return out
    }

    private static func prevCJKCheck(_ c: Character) -> Bool {
        guard let u = c.unicodeScalars.first else { return false }
        return (0x4E00...0x9FA5).contains(u.value)
    }

    /// 网页 E：括号短语里的半角连字符换成不换行连字符（避免 Word 在证号处折行）
    static func keepHyphen(_ s: String) -> String {
        guard let re = try? NSRegularExpression(pattern: "（[^）\\n]{0,40}）") else { return s }
        let ns = s as NSString
        var out = ""
        var last = 0
        for m in re.matches(in: s, range: NSRange(location: 0, length: ns.length)) {
            out += ns.substring(with: NSRange(location: last, length: m.range.location - last))
            let seg = ns.substring(with: m.range)
            out += seg.replacingOccurrences(of: "-", with: "\u{2011}")
            last = m.range.location + m.range.length
        }
        out += ns.substring(from: last)
        return out
    }

    /// 网页 D：标题结尾固定短语，放不下就整体移到下一行
    static func wrapTitle(_ text: String, suffix: String, _ w: Int) -> String {
        let s = text
        guard !suffix.isEmpty, s.count > suffix.count, s.hasSuffix(suffix) else {
            return wrap(s, w)
        }
        let head = String(s.dropLast(suffix.count))
        if head.isEmpty { return s }
        let wrapped = wrap(head, w)
        let lines = wrapped.split(separator: "\n", omittingEmptySubsequences: false)
        let last = lines.last.map(String.init) ?? ""
        let headW = width(head)
        let lastW = lines.count > 1 ? width(last) : headW - w * max(0, (headW - 1) / w)
        let needNew = lastW > 0 && lastW + width(suffix) > w
        return wrapped + (needNew ? "\n" : "") + suffix
    }

    /// 封面标题（网页 R：36 字宽）
    static func coverTitle(_ s: String) -> String {
        keepHyphen(wrapTitle(s, suffix: "竣工结算审核报告", 36))
    }

    /// 正文标题（网页 M：47 字宽）
    static func bodyTitle(_ s: String) -> String {
        keepHyphen(wrapTitle(s, suffix: "竣工结算审核报告", 47))
    }

    /// 封面表格行高（网页 z）
    static func coverHeight(_ title: String) -> Int {
        var lines = 0
        for l in coverTitle(title).split(separator: "\n", omittingEmptySubsequences: false) {
            lines += max(1, Int(ceil(Double(width(String(l))) / 36.0)))
        }
        let h = 13210 - (1680 + 800 * lines + 560 + 680) - 240
        return max(4200, min(9200, h))
    }

    // MARK: XML 基础

    static func esc(_ s: String) -> String {
        s.replacingOccurrences(of: "&", with: "&amp;")
            .replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;")
            .replacingOccurrences(of: "\"", with: "&quot;")
    }

    static func para(_ text: String, sz: Int = 28, font: String = "仿宋", jc: String? = nil,
                     line: Int = 560, first: Int = 0, pad: Int = 0, bold: Bool = false,
                     wordWrap: Bool = true) -> String {
        let ascii = font == "仿宋" ? "FangSong" : font
        var indAttr = ""
        if first > 0 {
            indAttr += " w:firstLine=\"\(first * sz * 10)\" w:firstLineChars=\"\(100 * first)\""
        }
        if pad > 0 {
            indAttr += " w:right=\"\(pad * sz * 10)\" w:rightChars=\"\(100 * pad)\""
        }
        let ind = indAttr.isEmpty ? "" : "<w:ind\(indAttr)/>"
        let wrap = wordWrap ? "<w:wordWrap w:val=\"false\"/>" : ""
        let spacing = wrap + "<w:spacing w:line=\"\(line)\" w:lineRule=\"exact\" w:before=\"0\" w:after=\"0\"/>"
        let jcXML = jc.map { "<w:jc w:val=\"\($0)\"/>" } ?? ""
        let rPr = "<w:rPr><w:rFonts w:ascii=\"\(ascii)\" w:hAnsi=\"\(ascii)\" w:eastAsia=\"\(font)\" w:cs=\"\(ascii)\" w:hint=\"eastAsia\"/>"
            + (bold ? "<w:b/><w:bCs/>" : "")
            + "<w:sz w:val=\"\(sz)\"/><w:szCs w:val=\"\(sz)\"/></w:rPr>"
        var runs = ""
        let segs = text.components(separatedBy: "\n")
        for (i, seg) in segs.enumerated() {
            if i > 0 { runs += "<w:br/>" }
            if !seg.isEmpty {
                let t = seg.replacingOccurrences(of: "\u{2011}", with: "-")
                runs += "<w:t xml:space=\"preserve\">\(esc(t))</w:t>"
            }
        }
        let body = text.isEmpty ? "" : "<w:r>\(rPr)\(runs)</w:r>"
        return "<w:p><w:pPr>\(spacing)\(ind)\(jcXML)\(rPr)</w:pPr>\(body)</w:p>"
    }

    static let coverTableHead = "<w:tbl><w:tblPr><w:tblW w:w=\"8200\" w:type=\"dxa\"/><w:jc w:val=\"center\"/>"
        + "<w:tblBorders><w:top w:val=\"none\" w:sz=\"0\" w:space=\"0\" w:color=\"auto\"/><w:left w:val=\"none\" w:sz=\"0\" w:space=\"0\" w:color=\"auto\"/>"
        + "<w:bottom w:val=\"none\" w:sz=\"0\" w:space=\"0\" w:color=\"auto\"/><w:right w:val=\"none\" w:sz=\"0\" w:space=\"0\" w:color=\"auto\"/>"
        + "<w:insideH w:val=\"none\" w:sz=\"0\" w:space=\"0\" w:color=\"auto\"/><w:insideV w:val=\"none\" w:sz=\"0\" w:space=\"0\" w:color=\"auto\"/></w:tblBorders>"
        + "<w:tblLayout w:type=\"fixed\"/><w:tblCellMar><w:top w:w=\"0\" w:type=\"dxa\"/><w:left w:w=\"0\" w:type=\"dxa\"/>"
        + "<w:bottom w:w=\"0\" w:type=\"dxa\"/><w:right w:w=\"0\" w:type=\"dxa\"/></w:tblCellMar></w:tblPr>"
        + "<w:tblGrid><w:gridCol w:w=\"8200\"/></w:tblGrid>"

    static func coverTable(title: String, company: String, date: String) -> String {
        coverTableHead
            + "<w:tr><w:trPr><w:cantSplit/><w:trHeight w:val=\"\(coverHeight(title))\" w:hRule=\"atLeast\"/></w:trPr>"
            + "<w:tc><w:tcPr><w:tcW w:w=\"8200\" w:type=\"dxa\"/><w:vAlign w:val=\"bottom\"/></w:tcPr>"
            + para(company, sz: 32, jc: "center", line: 680)
            + para(date, sz: 32, jc: "center", line: 680)
            + "</w:tc></w:tr></w:tbl>"
    }

    // MARK: 分节

    static func sectPr(landscape: Bool, footer: Bool, pageStart: Bool) -> String {
        var x = footer ? "<w:footerReference w:type=\"default\" r:id=\"rId3\"/>" : ""
        if landscape {
            x += "<w:pgSz w:w=\"16838\" w:h=\"11906\" w:orient=\"landscape\"/>"
            x += "<w:pgMar w:top=\"1000\" w:right=\"1000\" w:bottom=\"1000\" w:left=\"1000\" w:header=\"720\" w:footer=\"720\"/>"
        } else {
            x += "<w:pgSz w:w=\"11906\" w:h=\"16838\"/>"
            x += "<w:pgMar w:top=\"1814\" w:right=\"1854\" w:bottom=\"1814\" w:left=\"1854\" w:header=\"851\" w:footer=\"992\" w:gutter=\"0\"/>"
        }
        if pageStart { x += "<w:pgNumType w:start=\"1\"/>" }
        x += "<w:cols w:space=\"425\"/><w:docGrid w:type=\"lines\" w:linePitch=\"312\"/>"
        return x
    }

    static func sectionBreak(landscape: Bool, footer: Bool = true) -> String {
        "<w:p><w:pPr><w:sectPr>\(sectPr(landscape: landscape, footer: footer, pageStart: false))</w:sectPr></w:pPr></w:p>"
    }

    // MARK: 装配

    static func document(title: String, no: String, company: String, dateCN: String,
                         body: [Para], annexXML: String?, lastLandscape: Bool) -> Data {
        var out = "<?xml version=\"1.0\" encoding=\"UTF-8\" standalone=\"yes\"?>\n"
        out += "<w:document xmlns:w=\"http://schemas.openxmlformats.org/wordprocessingml/2006/main\" xmlns:r=\"http://schemas.openxmlformats.org/officeDocument/2006/relationships\"><w:body>"

        // 封面
        out += para("") + para("") + para("")
        out += para(coverTitle(title), sz: 44, jc: "center", line: 800, bold: true, wordWrap: false)
        out += para("")
        out += para(no, sz: 32, jc: "center", line: 680)
        out += coverTable(title: title, company: company, date: dateCN)
        out += "<w:p><w:r><w:br w:type=\"page\"/></w:r></w:p>"
        out += "<w:p><w:r><w:rPr><w:sz w:val=\"2\"/></w:rPr><w:t xml:space=\"preserve\"> </w:t></w:r></w:p>"
        out += "<w:p><w:pPr><w:sectPr>\(sectPr(landscape: false, footer: false, pageStart: false))</w:sectPr></w:pPr></w:p>"

        // 正文
        for p in body {
            if p.text.isEmpty {
                out += para("")
            } else if p.k == "title" {
                out += para(bodyTitle(p.text), sz: 32, jc: "center", line: 680, bold: true, wordWrap: false)
            } else if p.k == "center" {
                out += para(p.text, sz: 28, jc: "center", line: 640)
            } else if p.k == "right" {
                out += para(p.text, sz: 28, jc: "right", line: 560, pad: p.pad)
            } else {
                out += para(p.text, sz: 28, line: 560, first: p.indent > 0 ? 2 : 0)
            }
        }

        if let a = annexXML {
            out += "<w:p><w:pPr><w:sectPr>\(sectPr(landscape: false, footer: true, pageStart: true))</w:sectPr></w:pPr></w:p>"
            out += a
            out += "<w:sectPr>\(sectPr(landscape: lastLandscape, footer: true, pageStart: false))</w:sectPr>"
        } else {
            out += "<w:sectPr>\(sectPr(landscape: false, footer: true, pageStart: true))</w:sectPr>"
        }
        out += "</w:body></w:document>"

        return zip(out, title: title)
    }

    // MARK: 包部件

    static let stylesXml = "<?xml version=\"1.0\" encoding=\"UTF-8\" standalone=\"yes\"?>\n"
        + "<w:styles xmlns:w=\"http://schemas.openxmlformats.org/wordprocessingml/2006/main\"><w:docDefaults><w:rPrDefault><w:rPr>"
        + "<w:rFonts w:ascii=\"FangSong\" w:hAnsi=\"FangSong\" w:eastAsia=\"仿宋\" w:cs=\"FangSong\" w:hint=\"eastAsia\"/>"
        + "<w:sz w:val=\"28\"/><w:szCs w:val=\"28\"/><w:lang w:val=\"en-US\" w:eastAsia=\"zh-CN\"/></w:rPr></w:rPrDefault>"
        + "<w:pPrDefault><w:pPr><w:spacing w:before=\"0\" w:after=\"0\"/></w:pPr></w:pPrDefault></w:docDefaults>"
        + "<w:style w:type=\"paragraph\" w:default=\"1\" w:styleId=\"Normal\"><w:name w:val=\"Normal\"/><w:qFormat/></w:style></w:styles>"

    static let settingsXml = "<?xml version=\"1.0\" encoding=\"UTF-8\" standalone=\"yes\"?>\n"
        + "<w:settings xmlns:w=\"http://schemas.openxmlformats.org/wordprocessingml/2006/main\"><w:zoom w:percent=\"100\"/>"
        + "<w:defaultTabStop w:val=\"420\"/><w:themeFontLang w:val=\"en-US\" w:eastAsia=\"zh-CN\"/>"
        + "<w:compat><w:useFELayout/></w:compat></w:settings>"

    static let contentTypes = "<?xml version=\"1.0\" encoding=\"UTF-8\" standalone=\"yes\"?>\n"
        + "<Types xmlns=\"http://schemas.openxmlformats.org/package/2006/content-types\">"
        + "<Default Extension=\"rels\" ContentType=\"application/vnd.openxmlformats-package.relationships+xml\"/>"
        + "<Default Extension=\"xml\" ContentType=\"application/xml\"/>"
        + "<Override PartName=\"/word/document.xml\" ContentType=\"application/vnd.openxmlformats-officedocument.wordprocessingml.document.main+xml\"/>"
        + "<Override PartName=\"/word/styles.xml\" ContentType=\"application/vnd.openxmlformats-officedocument.wordprocessingml.styles+xml\"/>"
        + "<Override PartName=\"/word/settings.xml\" ContentType=\"application/vnd.openxmlformats-officedocument.wordprocessingml.settings+xml\"/>"
        + "<Override PartName=\"/word/footer1.xml\" ContentType=\"application/vnd.openxmlformats-officedocument.wordprocessingml.footer+xml\"/>"
        + "<Override PartName=\"/docProps/core.xml\" ContentType=\"application/vnd.openxmlformats-package.core-properties+xml\"/>"
        + "<Override PartName=\"/docProps/app.xml\" ContentType=\"application/vnd.openxmlformats-officedocument.extended-properties+xml\"/>"
        + "</Types>"

    static let rootRels = "<?xml version=\"1.0\" encoding=\"UTF-8\" standalone=\"yes\"?>\n"
        + "<Relationships xmlns=\"http://schemas.openxmlformats.org/package/2006/relationships\">"
        + "<Relationship Id=\"rId1\" Type=\"http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument\" Target=\"word/document.xml\"/>"
        + "<Relationship Id=\"rId2\" Type=\"http://schemas.openxmlformats.org/package/2006/relationships/metadata/core-properties\" Target=\"docProps/core.xml\"/>"
        + "<Relationship Id=\"rId3\" Type=\"http://schemas.openxmlformats.org/officeDocument/2006/relationships/extended-properties\" Target=\"docProps/app.xml\"/>"
        + "</Relationships>"

    static let docRels = "<?xml version=\"1.0\" encoding=\"UTF-8\" standalone=\"yes\"?>\n"
        + "<Relationships xmlns=\"http://schemas.openxmlformats.org/package/2006/relationships\">"
        + "<Relationship Id=\"rId1\" Type=\"http://schemas.openxmlformats.org/officeDocument/2006/relationships/styles\" Target=\"styles.xml\"/>"
        + "<Relationship Id=\"rId2\" Type=\"http://schemas.openxmlformats.org/officeDocument/2006/relationships/settings\" Target=\"settings.xml\"/>"
        + "<Relationship Id=\"rId3\" Type=\"http://schemas.openxmlformats.org/officeDocument/2006/relationships/footer\" Target=\"footer1.xml\"/>"
        + "</Relationships>"

    static func footerXml() -> String {
        let rpr = "<w:rPr><w:rFonts w:ascii=\"FangSong\" w:hAnsi=\"FangSong\" w:eastAsia=\"仿宋\" w:cs=\"FangSong\" w:hint=\"eastAsia\"/><w:sz w:val=\"21\"/><w:szCs w:val=\"21\"/></w:rPr>"
        func run(_ t: String) -> String { "<w:r>\(rpr)<w:t xml:space=\"preserve\">\(t)</w:t></w:r>" }
        func field(_ name: String, _ v: String) -> String {
            "<w:fldSimple w:instr=\" \(name)  \\* MERGEFORMAT \"><w:r>\(rpr)<w:t>\(v)</w:t></w:r></w:fldSimple>"
        }
        return "<?xml version=\"1.0\" encoding=\"UTF-8\" standalone=\"yes\"?>\n"
            + "<w:ftr xmlns:w=\"http://schemas.openxmlformats.org/wordprocessingml/2006/main\"><w:p><w:pPr><w:jc w:val=\"center\"/>"
            + "<w:spacing w:before=\"0\" w:after=\"0\" w:line=\"240\" w:lineRule=\"auto\"/>\(rpr)</w:pPr>"
            + run("第 ") + field("PAGE", "1") + run(" 页　共 ") + field("SECTIONPAGES", "1") + run(" 页")
            + "</w:p></w:ftr>"
    }

    static func coreXml(title: String) -> String {
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd'T'HH:mm:ss'Z'"
        f.timeZone = TimeZone(identifier: "UTC")
        let now = f.string(from: Date())
        return "<?xml version=\"1.0\" encoding=\"UTF-8\" standalone=\"yes\"?>\n"
            + "<cp:coreProperties xmlns:cp=\"http://schemas.openxmlformats.org/package/2006/metadata/core-properties\" "
            + "xmlns:dc=\"http://purl.org/dc/elements/1.1/\" xmlns:dcterms=\"http://purl.org/dc/terms/\" "
            + "xmlns:dcmitype=\"http://purl.org/dc/dcmitype/\" xmlns:xsi=\"http://www.w3.org/2001/XMLSchema-instance\">"
            + "<dc:title>\(esc(title.isEmpty ? "竣工结算审核报告" : title))</dc:title><dc:creator>涂博</dc:creator>"
            + "<cp:lastModifiedBy>涂博</cp:lastModifiedBy>"
            + "<dc:description>此文件为AI审核生成，如有需要请访问 https://aisj.tc.240513.xyz/</dc:description>"
            + "<dcterms:created xsi:type=\"dcterms:W3CDTF\">\(now)</dcterms:created>"
            + "<dcterms:modified xsi:type=\"dcterms:W3CDTF\">\(now)</dcterms:modified></cp:coreProperties>"
    }

    static let appXml = "<?xml version=\"1.0\" encoding=\"UTF-8\" standalone=\"yes\"?>\n"
        + "<Properties xmlns=\"http://schemas.openxmlformats.org/officeDocument/2006/extended-properties\" "
        + "xmlns:vt=\"http://schemas.openxmlformats.org/officeDocument/2006/docPropsVTypes\">"
        + "<Application>ACC核查</Application><Company>涂博</Company>"
        + "<Comments>此文件为AI审核生成，如有需要请访问 https://aisj.tc.240513.xyz/</Comments></Properties>"

    static func zip(_ documentXml: String, title: String) -> Data {
        let parts: [(name: String, data: [UInt8])] = [
            ("[Content_Types].xml", Array(contentTypes.utf8)),
            ("_rels/.rels", Array(rootRels.utf8)),
            ("word/document.xml", Array(documentXml.utf8)),
            ("word/styles.xml", Array(stylesXml.utf8)),
            ("word/settings.xml", Array(settingsXml.utf8)),
            ("word/footer1.xml", Array(footerXml().utf8)),
            ("word/_rels/document.xml.rels", Array(docRels.utf8)),
            ("docProps/core.xml", Array(coreXml(title: title).utf8)),
            ("docProps/app.xml", Array(appXml.utf8))
        ]
        return ZipWrite.build(parts)
    }
}

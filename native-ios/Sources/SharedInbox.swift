import SwiftUI

/// 收「分享扩展」投递到 App Group 的内容：扩展只负责落盘，登录后的主 App 统一导入文件管理。
/// 文件名规则：`yyyyMMdd-HHmmss-原名`，导入时去掉时间前缀。
@MainActor
enum SharedInbox {
    static let groupID = "group.com.acc.tb"
    private static let inboxName = "ShareInbox"

    static func consume() {
        guard let container = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: groupID) else { return }
        let inbox = container.appendingPathComponent(inboxName, isDirectory: true)
        let fm = FileManager.default
        guard let batches = try? fm.contentsOfDirectory(at: inbox, includingPropertiesForKeys: [.isDirectoryKey]) else { return }

        var saved = 0
        var lastCat: AccCat = .annex
        for batch in batches {
            guard (try? batch.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true else { continue }
            let files = (try? fm.contentsOfDirectory(at: batch, includingPropertiesForKeys: nil)) ?? []
            for f in files {
                guard let data = try? Data(contentsOf: f), !data.isEmpty else { continue }
                let name = stripStamp(f.lastPathComponent)
                let cat = ImportCenter.category(forExt: f.pathExtension) ?? .annex
                guard FileStore.shared.saveReplace(data, name: name, cat) != nil else { continue }
                saved += 1
                lastCat = cat
            }
            try? fm.removeItem(at: batch)
        }

        if saved > 0 {
            ToastHub.shared.show("已从分享导入 \(saved) 个文件到「文件管理 · \(lastCat.rawValue)」")
            NotificationCenter.default.post(name: ImportCenter.doneNote, object: nil)
        }
    }

    private static func stripStamp(_ name: String) -> String {
        guard let r = name.range(of: #"^\d{8}-\d{6}-"#, options: .regularExpression) else { return name }
        let rest = String(name[r.upperBound...])
        return rest.isEmpty ? name : rest
    }
}

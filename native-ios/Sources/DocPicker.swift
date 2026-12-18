import SwiftUI
import UniformTypeIdentifiers

// MARK: - 文档选择器（UIKit 版）

/// SwiftUI 的 `.fileImporter` 在 iOS 26 上会出现「文件能看见、点了没反应」，
/// 尤其选 App 自己「文件」目录里的文件时几乎必现（open-in-place 是原地打开，
/// 自家容器里的文件会被判为不可用直接吞掉点击）。
/// 这里换成 UIKit 的 `UIDocumentPickerViewController`，并固定 `asCopy: true`：
/// 选完系统直接把副本拷进 App 沙盒，任何来源的文件都能选中。
struct DocPicker: UIViewControllerRepresentable {
    /// 允许的类型；传 [.item] 等于不做限制
    var types: [UTType] = [.item]
    /// 打开时直接停在这个目录（默认 App 自己的「爱查查」，文件就在眼前）
    var startDir: URL? = FileStore.shared.root
    var onPick: (URL) -> Void
    var onCancel: () -> Void = {}

    func makeUIViewController(context: Context) -> UIDocumentPickerViewController {
        let vc = UIDocumentPickerViewController(forOpeningContentTypes: types, asCopy: true)
        vc.allowsMultipleSelection = false
        vc.shouldShowFileExtensions = true
        if let d = startDir, FileManager.default.fileExists(atPath: d.path) {
            vc.directoryURL = d
        }
        vc.delegate = context.coordinator
        return vc
    }

    func updateUIViewController(_ vc: UIDocumentPickerViewController, context: Context) {}

    func makeCoordinator() -> Coord { Coord(self) }

    final class Coord: NSObject, UIDocumentPickerDelegate {
        var parent: DocPicker
        init(_ parent: DocPicker) { self.parent = parent }

        func documentPicker(_ controller: UIDocumentPickerViewController,
                            didPickDocumentsAt urls: [URL]) {
            if let u = urls.first {
                parent.onPick(u)
            } else {
                parent.onCancel()
            }
        }

        func documentPickerWasCancelled(_ controller: UIDocumentPickerViewController) {
            parent.onCancel()
        }
    }
}

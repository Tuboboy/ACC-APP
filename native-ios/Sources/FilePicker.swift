import SwiftUI
import UniformTypeIdentifiers
#if canImport(UIKit)
import UIKit
#endif

/// 系统文件选择器（UIDocumentPickerViewController 封装）
///
/// 为什么不用 SwiftUI 的 `.fileImporter`：
/// iOS 上 `.fileImporter` 的回调在几种情况下会**静默丢失** —— 视图身份在弹窗期间被重建
/// （列表刷新、@Published 变化、Tab 切换）、弹窗挂在被 NavigationStack 重建的视图上、
/// 或者选中 iCloud 未下载完成的文件时。表现就是「勾了文件、点了打开，页面毫无反应」。
/// 这里直接包一层 UIKit 的 picker，用 delegate 回调，`asCopy: true` 让系统把文件拷进
/// 应用临时目录后再交给我们，不必再处理 security-scoped 书签和 iCloud 下载。
struct FilePicker: UIViewControllerRepresentable {
    var types: [UTType]
    var allowsMultiple: Bool
    var onPick: ([URL]) -> Void
    var onCancel: () -> Void

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeUIViewController(context: Context) -> UIDocumentPickerViewController {
        let vc = UIDocumentPickerViewController(forOpeningContentTypes: types, asCopy: true)
        vc.allowsMultipleSelection = allowsMultiple
        vc.delegate = context.coordinator
        vc.shouldShowFileExtensions = true
        return vc
    }

    func updateUIViewController(_ uiViewController: UIDocumentPickerViewController, context: Context) {
        context.coordinator.parent = self
    }

    final class Coordinator: NSObject, UIDocumentPickerDelegate {
        var parent: FilePicker
        init(_ parent: FilePicker) { self.parent = parent }

        func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
            parent.onPick(urls)
        }

        func documentPickerWasCancelled(_ controller: UIDocumentPickerViewController) {
            parent.onCancel()
        }
    }
}

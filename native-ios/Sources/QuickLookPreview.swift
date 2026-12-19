import SwiftUI
import QuickLook

#if os(macOS)
import Quartz

/// Mac 上用系统 Quick Look（QLPreviewView）渲染，与「访达」空格预览同一套渲染器
struct QuickLookPreview: NSViewRepresentable {
    let url: URL

    func makeNSView(context: Context) -> QLPreviewView {
        let v = QLPreviewView(frame: .zero, style: .normal) ?? QLPreviewView(frame: .zero)
        guard let view = v else { return QLPreviewView(frame: .zero) }
        view.previewItem = url as NSURL
        view.autostarts = true
        return view
    }

    func updateNSView(_ v: QLPreviewView, context: Context) {
        if (v.previewItem as? URL) != url { v.previewItem = url as NSURL }
    }
}

#else

/// 用系统 QuickLook 渲染 Office 文档（与 iOS「文件」App、邮件附件同一套渲染器）：
/// 表格框线、页边距、分页都是文档自身的排版，跟电脑端 Word 看到的一致。
struct QuickLookPreview: UIViewControllerRepresentable {
    let url: URL

    func makeUIViewController(context: Context) -> QLPreviewController {
        let c = QLPreviewController()
        c.dataSource = context.coordinator
        c.delegate = context.coordinator
        c.view.backgroundColor = UIColor.secondarySystemBackground
        return c
    }

    func updateUIViewController(_ c: QLPreviewController, context: Context) {
        if context.coordinator.url != url {
            context.coordinator.url = url
            c.reloadData()
        }
    }

    func makeCoordinator() -> Coord { Coord(url: url) }

    final class Coord: NSObject, QLPreviewControllerDataSource, QLPreviewControllerDelegate {
        var url: URL
        init(url: URL) { self.url = url }

        func numberOfPreviewItems(in controller: QLPreviewController) -> Int { 1 }

        func previewController(_ controller: QLPreviewController, previewItemAt index: Int) -> QLPreviewItem {
            url as NSURL
        }
    }
}

#endif

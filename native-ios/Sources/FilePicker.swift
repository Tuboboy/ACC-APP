import SwiftUI
import UniformTypeIdentifiers
#if canImport(UIKit)
import UIKit
#endif

// MARK: - 直接呈现（不经 SwiftUI sheet）

/// `FilePicker` 的 UIKit 直连版。
///
/// 为什么不把它塞进 `.sheet { FilePicker(...) }`：
/// 文档选择器自己就是一层模态，再套一层 SwiftUI sheet 等于连弹两次。iPad 上尤其明显 ——
/// 系统先给 sheet 做一次「变暗 + 出卡片」的动画，选择器自己再走一次呈现，
/// 两次叠加就成了整页闪一下、背景也跟着闪。直接从最上层控制器 present，
/// 只有一次动画，iPad / iPhone 表现一致。
final class DocPickerLauncher: NSObject, UIDocumentPickerDelegate {
    static private(set) var current: DocPickerLauncher?

    private var onPick: ([URL]) -> Void = { _ in }
    private var onCancel: () -> Void = {}

    static func present(types: [UTType],
                        allowsMultiple: Bool = false,
                        onPick: @escaping ([URL]) -> Void,
                        onCancel: @escaping () -> Void = {}) {
        // 上一个还没收尾就忽略，避免连点弹出两层
        guard current == nil, let host = topViewController() else { return }
        let launcher = DocPickerLauncher()
        launcher.onPick = onPick
        launcher.onCancel = onCancel
        current = launcher

        let vc = UIDocumentPickerViewController(forOpeningContentTypes: types, asCopy: true)
        vc.allowsMultipleSelection = allowsMultiple
        vc.shouldShowFileExtensions = true
        vc.delegate = launcher
        #if canImport(UIKit)
        if UIDevice.current.userInterfaceIdiom == .pad {
            // iPad 上默认是居中小卡片，内容会显得憋屈；按页面尺寸给足空间
            vc.modalPresentationStyle = .pageSheet
        }
        #endif
        host.present(vc, animated: true)
    }

    func documentPicker(_ controller: UIDocumentPickerViewController,
                        didPickDocumentsAt urls: [URL]) {
        let cb = onPick
        DocPickerLauncher.current = nil
        cb(urls)
    }

    func documentPickerWasCancelled(_ controller: UIDocumentPickerViewController) {
        let cb = onCancel
        DocPickerLauncher.current = nil
        cb()
    }

    /// 当前最上层可用来 present 的控制器（沿 presentedViewController 一路往下）
    static func topViewController() -> UIViewController? {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        let scene = scenes.first { $0.activationState == .foregroundActive } ?? scenes.first
        var vc = scene?.windows.first { $0.isKeyWindow }?.rootViewController
            ?? scene?.windows.first?.rootViewController
        while let presented = vc?.presentedViewController { vc = presented }
        return vc
    }
}

import SwiftUI
import AppKit
import UniformTypeIdentifiers

// MARK: - Mac 版文档选择器（与 iOS 的 DocPicker 同签名，换成 NSOpenPanel）

struct DocPicker: View {
    var types: [UTType] = [.item]
    var startDir: URL? = FileStore.shared.root
    var onPick: (URL) -> Void
    var onCancel: () -> Void = {}

    @State private var opened = false

    var body: some View {
        VStack(spacing: 10) {
            ProgressView()
            Text("正在打开文件选择器…").font(.system(size: 12)).foregroundStyle(.secondary)
        }
        .frame(width: 260, height: 120)
        .onAppear {
            guard !opened else { return }
            opened = true
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
                let panel = NSOpenPanel()
                panel.allowsMultipleSelection = false
                panel.canChooseDirectories = false
                panel.canChooseFiles = true
                panel.allowedContentTypes = types
                if let d = startDir, FileManager.default.fileExists(atPath: d.path) {
                    panel.directoryURL = d
                }
                panel.begin { resp in
                    if resp == .OK, let u = panel.url {
                        onPick(u)
                    } else {
                        onCancel()
                    }
                }
            }
        }
    }
}

// MARK: - Mac 版「直接呈现」的文件选择器
//
// iOS 新版改成 DocPickerLauncher.present(...) 直接弹 UIDocumentPicker（不再套 SwiftUI sheet）。
// Mac 上对应的就是直接 begin 一个 NSOpenPanel，签名保持一致，调用点不用改。

#if os(macOS)
final class DocPickerLauncher {
    static private(set) var current: DocPickerLauncher?

    private var onPick: ([URL]) -> Void = { _ in }
    private var onCancel: () -> Void = {}

    static func present(types: [UTType],
                        allowsMultiple: Bool = false,
                        onPick: @escaping ([URL]) -> Void,
                        onCancel: @escaping () -> Void = {}) {
        // 上一个还没收尾就忽略，避免连点弹两层
        guard current == nil else { return }
        let launcher = DocPickerLauncher()
        launcher.onPick = onPick
        launcher.onCancel = onCancel
        current = launcher

        let panel = NSOpenPanel()
        panel.allowsMultipleSelection = allowsMultiple
        panel.canChooseDirectories = false
        panel.canChooseFiles = true
        panel.allowedContentTypes = types
        panel.prompt = "选择"
        panel.message = allowsMultiple ? "可按住 ⌘ 或 ⇧ 多选" : "选择文件"

        panel.begin { resp in
            let pick = launcher.onPick
            let cancel = launcher.onCancel
            DocPickerLauncher.current = nil
            if resp == .OK, !panel.urls.isEmpty {
                pick(panel.urls)
            } else {
                cancel()
            }
        }
    }
}
#endif

// MARK: - Mac 版系统文件选择器（与 iOS FilePicker 同签名，支持多选）

#if os(macOS)
struct FilePicker: View {
    var types: [UTType]
    var allowsMultiple: Bool
    var onPick: ([URL]) -> Void
    var onCancel: () -> Void

    @State private var opened = false

    var body: some View {
        VStack(spacing: 10) {
            ProgressView()
            Text("正在打开文件选择器…").font(.system(size: 12)).foregroundStyle(.secondary)
        }
        .frame(width: 260, height: 120)
        .onAppear {
            guard !opened else { return }
            opened = true
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
                let panel = NSOpenPanel()
                panel.allowsMultipleSelection = allowsMultiple
                panel.canChooseDirectories = false
                panel.canChooseFiles = true
                panel.allowedContentTypes = types
                panel.begin { resp in
                    if resp == .OK {
                        onPick(panel.urls)
                    } else {
                        onCancel()
                    }
                }
            }
        }
    }
}
#endif

import UIKit
import UniformTypeIdentifiers

/// 系统分享面板里的「爱查查」入口：把文字、链接、图片、文件收进 App Group，
/// 主 App 下次进前台时统一导入「文件管理」。
final class ShareViewController: UIViewController {

    private static let groupID = "group.com.acc.tb"

    private let titleLabel = UILabel()
    private let detailLabel = UILabel()
    private let saveButton = UIButton(type: .system)
    private let cancelButton = UIButton(type: .system)
    private let spinner = UIActivityIndicatorView(style: .medium)
    private var payloadCount = 0

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = UIColor.black.withAlphaComponent(0.28)

        let card = UIView()
        card.backgroundColor = .secondarySystemGroupedBackground
        card.layer.cornerRadius = 20
        card.layer.cornerCurve = .continuous
        card.translatesAutoresizingMaskIntoConstraints = false

        let icon = UIImageView(image: UIImage(systemName: "doc.text.magnifyingglass"))
        icon.tintColor = UIColor(red: 0.12, green: 0.42, blue: 0.92, alpha: 1)
        icon.contentMode = .scaleAspectFit
        icon.translatesAutoresizingMaskIntoConstraints = false

        titleLabel.text = "保存到爱查查"
        titleLabel.font = .systemFont(ofSize: 17, weight: .semibold)
        titleLabel.textAlignment = .center

        detailLabel.text = "正在读取分享内容…"
        detailLabel.font = .systemFont(ofSize: 13)
        detailLabel.textColor = .secondaryLabel
        detailLabel.textAlignment = .center
        detailLabel.numberOfLines = 0

        saveButton.setTitle("保存到「文件管理」", for: .normal)
        saveButton.titleLabel?.font = .systemFont(ofSize: 16, weight: .semibold)
        saveButton.backgroundColor = UIColor(red: 0.12, green: 0.42, blue: 0.92, alpha: 1)
        saveButton.setTitleColor(.white, for: .normal)
        saveButton.layer.cornerRadius = 23
        saveButton.heightAnchor.constraint(equalToConstant: 46).isActive = true
        saveButton.addTarget(self, action: #selector(saveTapped), for: .touchUpInside)
        saveButton.isEnabled = false

        cancelButton.setTitle("取消", for: .normal)
        cancelButton.titleLabel?.font = .systemFont(ofSize: 14)
        cancelButton.setTitleColor(.secondaryLabel, for: .normal)
        cancelButton.addTarget(self, action: #selector(cancelTapped), for: .touchUpInside)

        spinner.hidesWhenStopped = true
        spinner.startAnimating()

        let stack = UIStackView(arrangedSubviews: [icon, titleLabel, detailLabel, spinner, saveButton, cancelButton])
        stack.axis = .vertical
        stack.spacing = 12
        stack.alignment = .fill
        stack.translatesAutoresizingMaskIntoConstraints = false
        icon.heightAnchor.constraint(equalToConstant: 44).isActive = true

        card.addSubview(stack)
        view.addSubview(card)

        NSLayoutConstraint.activate([
            card.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            card.centerYAnchor.constraint(equalTo: view.centerYAnchor),
            card.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 28),
            card.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -28),

            stack.topAnchor.constraint(equalTo: card.topAnchor, constant: 22),
            stack.bottomAnchor.constraint(equalTo: card.bottomAnchor, constant: -18),
            stack.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 20),
            stack.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -20)
        ])

        Task { await prepare() }
    }

    // MARK: - 读取分享内容

    private func prepare() async {
        guard FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: Self.groupID) != nil else {
            await MainActor.run {
                spinner.stopAnimating()
                detailLabel.text = "当前安装方式没有 App Group 权限，无法接收分享。\n自签时请在描述文件里勾选 App Group（group.com.acc.tb）。"
                detailLabel.textColor = .systemRed
                saveButton.isEnabled = false
            }
            return
        }

        let providers = (extensionContext?.inputItems as? [NSExtensionItem] ?? [])
            .flatMap { $0.attachments ?? [] }
        payloadCount = providers.count

        await MainActor.run {
            spinner.stopAnimating()
            if providers.isEmpty {
                detailLabel.text = "没有可保存的内容"
            } else if providers.count == 1 {
                detailLabel.text = "1 项内容将存入「文件管理」，Word 进报告、Excel 进附表，其他进附表。"
                saveButton.isEnabled = true
            } else {
                detailLabel.text = "\(providers.count) 项内容将存入「文件管理」，Word 进报告、Excel 进附表，其他进附表。"
                saveButton.isEnabled = true
            }
        }
    }

    // MARK: - 落盘到 App Group

    @objc private func saveTapped() {
        saveButton.isEnabled = false
        cancelButton.isEnabled = false
        spinner.startAnimating()
        detailLabel.text = "正在保存…"

        Task {
            let providers = (extensionContext?.inputItems as? [NSExtensionItem] ?? [])
                .flatMap { $0.attachments ?? [] }
            let count = await SharedWriter.write(providers: providers)
            await MainActor.run {
                spinner.stopAnimating()
                if count > 0 {
                    detailLabel.text = "已保存 \(count) 项，回到爱查查即可在「文件管理」看到。"
                    detailLabel.textColor = .secondaryLabel
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.7) {
                        self.extensionContext?.completeRequest(returningItems: [], completionHandler: nil)
                    }
                } else {
                    detailLabel.text = "保存失败，请重试或直接在爱查查里选择文件。"
                    detailLabel.textColor = .systemRed
                    saveButton.isEnabled = true
                    cancelButton.isEnabled = true
                }
            }
        }
    }

    @objc private func cancelTapped() {
        extensionContext?.cancelRequest(withError: NSError(domain: "acc.share", code: -1))
    }
}

/// 把分享内容写进 App Group 的 ShareInbox/<批次>/，主 App 负责导入。
private enum SharedWriter {
    static let groupID = "group.com.acc.tb"

    static func write(providers: [NSItemProvider]) async -> Int {
        guard let container = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: groupID) else {
            return 0
        }
        let stamp = Self.stamp()
        let batch = container
            .appendingPathComponent("ShareInbox", isDirectory: true)
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        try? FileManager.default.createDirectory(at: batch, withIntermediateDirectories: true)

        var saved = 0
        for (idx, p) in providers.enumerated() {
            if let n = await writeFile(p, to: batch, index: idx, stamp: stamp) {
                saved += n
            } else if let n = await writeImage(p, to: batch, index: idx, stamp: stamp) {
                saved += n
            } else if let n = await writeText(p, to: batch, index: idx, stamp: stamp) {
                saved += n
            }
        }
        if saved == 0 { try? FileManager.default.removeItem(at: batch) }
        return saved
    }

    // MARK: 文件

    private static func writeFile(_ p: NSItemProvider, to dir: URL, index: Int, stamp: String) async -> Int? {
        guard p.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier),
              let raw = await loadItem(p, UTType.fileURL.identifier) else { return nil }
        var src: URL?
        if let u = raw as? URL { src = u }
        else if let d = raw as? Data { src = URL(dataRepresentation: d, relativeTo: nil) }
        else if let s = raw as? String { src = URL(string: s) }
        guard let url = src, url.isFileURL else { return nil }

        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }

        let name = url.lastPathComponent.isEmpty ? "分享文件-\(index)" : url.lastPathComponent
        let dst = dir.appendingPathComponent("\(stamp)-\(name)")
        do {
            try FileManager.default.copyItem(at: url, to: dst)
            return 1
        } catch {
            if let data = try? Data(contentsOf: url), (try? data.write(to: dst)) != nil { return 1 }
            return nil
        }
    }

    // MARK: 图片

    private static func writeImage(_ p: NSItemProvider, to dir: URL, index: Int, stamp: String) async -> Int? {
        guard p.hasItemConformingToTypeIdentifier(UTType.image.identifier),
              let data = await loadData(p, UTType.image.identifier), !data.isEmpty else { return nil }
        // 按真实图片类型取扩展名，避免把 JPEG / HEIC 写成 .png 打不开
        let typeID = p.registeredTypeIdentifiers.first { UTType($0)?.conforms(to: .image) == true }
        let ext = typeID.flatMap { UTType($0)?.preferredFilenameExtension } ?? "jpg"
        let dst = dir.appendingPathComponent("\(stamp)-图片\(index + 1).\(ext)")
        return (try? data.write(to: dst)) != nil ? 1 : nil
    }

    // MARK: 文字 / 链接

    private static func writeText(_ p: NSItemProvider, to dir: URL, index: Int, stamp: String) async -> Int? {
        if p.hasItemConformingToTypeIdentifier(UTType.url.identifier),
           let raw = await loadItem(p, UTType.url.identifier) {
            let text: String?
            if let u = raw as? URL { text = u.absoluteString }
            else if let s = raw as? String { text = s }
            else { text = nil }
            if let t = text, !t.isEmpty {
                let dst = dir.appendingPathComponent("\(stamp)-分享链接\(index + 1).txt")
                return (try? Data(t.utf8).write(to: dst)) != nil ? 1 : nil
            }
        }
        guard p.hasItemConformingToTypeIdentifier(UTType.plainText.identifier),
              let raw = await loadItem(p, UTType.plainText.identifier) else { return nil }
        let text: String?
        if let s = raw as? String { text = s }
        else if let d = raw as? Data { text = String(data: d, encoding: .utf8) }
        else if let a = raw as? NSAttributedString { text = a.string }
        else { text = nil }
        guard let t = text, !t.isEmpty else { return nil }
        let dst = dir.appendingPathComponent("\(stamp)-分享文字\(index + 1).txt")
        return (try? Data(t.utf8).write(to: dst)) != nil ? 1 : nil
    }

    // MARK: 工具

    private static func stamp() -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyyMMdd-HHmmss"
        return f.string(from: Date())
    }

    private static func loadItem(_ p: NSItemProvider, _ type: String) async -> NSSecureCoding? {
        await withCheckedContinuation { cont in
            p.loadItem(forTypeIdentifier: type, options: nil) { item, _ in
                cont.resume(returning: item)
            }
        }
    }

    private static func loadData(_ p: NSItemProvider, _ type: String) async -> Data? {
        await withCheckedContinuation { cont in
            p.loadDataRepresentation(forTypeIdentifier: type) { data, _ in
                cont.resume(returning: data)
            }
        }
    }
}

import SwiftUI
#if canImport(UIKit)
import UIKit
#endif

// MARK: - 联系作者（QQ / 微信 + 二维码）

struct ContactAuthorSheet: View {
    @EnvironmentObject private var app: AppModel
    @Environment(\.dismiss) private var dismiss
    @State private var tab = "wx"
    @State private var copied = ""
    /// 内容自然高度（按真实内容量，不复制视图）
    @State private var hugH: CGFloat = 0

    private let qq = "136356939"
    private let wechat = "Worker8848"

    private var qrURL: URL? {
        let base: String = app.base ?? ""
        let k: String = tab
        let stamp: Int = Int(Date().timeIntervalSince1970 / 60)
        let text: String = base + "/api/qr/file?k=" + k + "&t=" + String(stamp)
        return URL(string: text)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 14) {
                    VStack(spacing: 5) {
                        Text("涂博")
                            .font(.system(size: 17, weight: .semibold))
                        Text("爱查查 · 作者")
                            .font(.system(size: 12))
                            .foregroundStyle(.secondary)
                    }
                    .padding(.top, 8)

                    contactRow(title: "QQ", value: qq, symbol: "message.fill")
                    contactRow(title: "微信", value: wechat, symbol: "bubble.left.and.bubble.right.fill")

                    Picker("二维码", selection: $tab) {
                        Text("微信").tag("wx")
                        Text("QQ").tag("qq")
                    }
                    .pickerStyle(.segmented)
                    .padding(.horizontal, 4)
                    .padding(.top, 4)

                    ZStack {
                        RoundedRectangle(cornerRadius: 18, style: .continuous)
                            .fill(Color(uiColor: .secondarySystemGroupedBackground))
                            .frame(width: 250, height: 250)
                        if let u = qrURL {
                            AsyncImage(url: u) { phase in
                                switch phase {
                                case .success(let img):
                                    img.resizable().scaledToFit().frame(width: 226, height: 226)
                                case .failure:
                                    Text("作者暂未上传该二维码")
                                        .font(.system(size: 13))
                                        .foregroundStyle(.secondary)
                                default:
                                    ProgressView()
                                }
                            }
                        }
                    }

                    Text("长按二维码可保存，或用另一台手机扫码添加")
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)

                    if !copied.isEmpty {
                        Text("已复制" + copied)
                            .font(.system(size: 12))
                            .foregroundStyle(.green)
                    }
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 24)
                .background {
                    GeometryReader { g in
                        Color.clear
                            .onAppear { hugH = g.size.height }
                            .onChange(of: g.size.height) { hugH = $0 }
                    }
                }
            }
            .navigationTitle("联系作者")
            .navigationBarTitleDisplayMode(.inline)
        }
        .presentationDetents([.height(min(max(hugH + 30, 420), 860))])
        .presentationDragIndicator(.visible)
        #if DEBUG
        .overlay(alignment: .topLeading) {
            if ProcessInfo.processInfo.arguments.contains("-sheetProbe") {
                Text("hug \(Int(hugH))").font(.system(size: 11, weight: .bold, design: .monospaced))
                    .foregroundStyle(.red).padding(3).background(.white)
            }
        }
        #endif
    }

    private func contactRow(title: String, value: String, symbol: String) -> some View {
        HStack(spacing: 12) {
            Image(systemName: symbol)
                .font(.system(size: 15))
                .frame(width: 26)
                .foregroundStyle(Color.accentColor)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.system(size: 11)).foregroundStyle(.secondary)
                Text(value).font(.system(size: 16, weight: .medium, design: .monospaced))
                    .textSelection(.enabled)
            }
            Spacer()
            Button {
                UIPasteboard.general.string = value
                copied = title + " " + value
                Haptics.light()
            } label: {
                Text("复制")
                    .font(.system(size: 12))
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .background(Color.accentColor.opacity(0.12), in: Capsule())
            }
            .buttonStyle(.plain)
        }
        .padding(12)
        .background(Color(uiColor: .secondarySystemGroupedBackground),
                    in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }
}

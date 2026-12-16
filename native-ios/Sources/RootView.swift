import SwiftUI
import WebKit

struct RootView: View {
    @EnvironmentObject private var app: AppModel
    @ObservedObject private var web = WebController.shared
    @State private var tab: Int = 0
    @State private var showMore = false
    @State private var skeletonGone = false

    private var showSkeleton: Bool {
        if app.phase == .failed { return false }
        if !skeletonGone { return true }
        return !web.loaded
    }

    var body: some View {
        ZStack {
            Color(uiColor: .systemGroupedBackground).ignoresSafeArea()

            WebArea()
                .opacity(app.phase == .failed ? 0 : 1)

            if showSkeleton {
                SkeletonView()
                    .transition(.opacity)
                    .zIndex(2)
            }

            if app.phase == .failed {
                FailView().zIndex(3)
            }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            NativeTabBar(selected: $tab, host: app.baseLabel) { which in
                switch which {
                case 0:
                    tab = 0
                    web.scrollTop()
                case 1:
                    tab = 1
                    web.openRecords()
                default:
                    Haptics.light()
                    showMore = true
                }
            }
        }
        .ignoresSafeArea(.keyboard, edges: .bottom)
        .onChange(of: web.loaded) { loaded in
            if loaded {
                withAnimation(.easeOut(duration: 0.28)) { skeletonGone = true }
            }
        }
        .sheet(isPresented: $showMore) {
            MoreView()
                .environmentObject(app)
                .presentationDetents([.large])
        }
    }
}

/// 单例 WebView 的宿主
struct WebArea: UIViewRepresentable {
    func makeUIView(context: Context) -> WKWebViewBox {
        WKWebViewBox(webView: WebController.shared.webView)
    }

    func updateUIView(_ uiView: WKWebViewBox, context: Context) {}
}

/// 包一层，避免 SwiftUI 直接持有 WKWebView 时的复用问题
final class WKWebViewBox: UIView {
    private let inner: WKWebView
    init(webView: WKWebView) {
        inner = webView
        super.init(frame: .zero)
        backgroundColor = .clear
        inner.translatesAutoresizingMaskIntoConstraints = false
        addSubview(inner)
        NSLayoutConstraint.activate([
            inner.leadingAnchor.constraint(equalTo: leadingAnchor),
            inner.trailingAnchor.constraint(equalTo: trailingAnchor),
            inner.topAnchor.constraint(equalTo: topAnchor),
            inner.bottomAnchor.constraint(equalTo: bottomAnchor)
        ])
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
}

// MARK: - 底部原生 Tab

struct NativeTabBar: View {
    @Binding var selected: Int
    let host: String
    let onTap: (Int) -> Void

    var body: some View {
        HStack(spacing: 2) {
            item(0, "核查", "square.stack.3d.up.fill")
            item(1, "记录", "list.bullet.rectangle.portrait.fill")
            Button {
                onTap(2)
            } label: {
                VStack(spacing: 4) {
                    Image(systemName: "ellipsis.circle.fill")
                        .font(.system(size: 21, weight: .regular))
                    Text("更多")
                        .font(.system(size: 10, weight: .medium))
                }
                .frame(maxWidth: .infinity)
                .foregroundStyle(Color.secondary)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
        .padding(.top, 8)
        .padding(.horizontal, 8)
        .background(.bar)
        .overlay(alignment: .top) {
            Rectangle()
                .fill(Color.primary.opacity(0.08))
                .frame(height: 0.5)
        }
    }

    private func item(_ index: Int, _ title: String, _ symbol: String) -> some View {
        Button {
            Haptics.select()
            onTap(index)
        } label: {
            VStack(spacing: 4) {
                Image(systemName: symbol)
                    .font(.system(size: 21, weight: .regular))
                Text(title)
                    .font(.system(size: 10, weight: .medium))
            }
            .frame(maxWidth: .infinity)
            .foregroundStyle(selected == index ? Color.accentColor : Color.secondary)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

// MARK: - 全线路不通

struct FailView: View {
    @EnvironmentObject private var app: AppModel

    var body: some View {
        VStack(spacing: 18) {
            Image(systemName: "wifi.exclamationmark")
                .font(.system(size: 44, weight: .light))
                .foregroundStyle(.secondary)

            VStack(spacing: 6) {
                Text("连不上核查服务")
                    .font(.system(size: 19, weight: .semibold))
                Text(app.failReason ?? "请检查网络后重试")
                    .font(.system(size: 13))
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }

            VStack(spacing: 10) {
                ForEach(AppModel.hosts, id: \.self) { host in
                    Button {
                        Haptics.light()
                        app.use(host)
                    } label: {
                        HStack {
                            Image(systemName: "network")
                            Text(URL(string: host)?.host ?? host)
                                .font(.system(size: 14, weight: .medium))
                            Spacer()
                            Image(systemName: "chevron.right")
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(.tertiary)
                        }
                        .padding(.horizontal, 16)
                        .frame(height: 48)
                        .background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 14))
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 24)

            Button {
                Haptics.medium()
                app.start()
            } label: {
                Text("重新自动选择")
                    .font(.system(size: 15, weight: .semibold))
                    .padding(.horizontal, 22)
                    .frame(height: 44)
                    .background(Color.accentColor, in: Capsule())
                    .foregroundStyle(.white)
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 8)
    }
}

// MARK: - 骨架屏

struct SkeletonView: View {
    @State private var shimmer = false

    var body: some View {
        ZStack {
            Color(uiColor: .systemGroupedBackground)
            VStack(spacing: 14) {
                block(height: 44, radius: 22)
                    .padding(.top, 6)
                ForEach(0..<3, id: \.self) { i in
                    VStack(alignment: .leading, spacing: 12) {
                        block(width: 140, height: 18, radius: 9)
                        block(height: 12, radius: 6)
                        block(width: 220, height: 12, radius: 6)
                        if i == 0 {
                            block(height: 96, radius: 14)
                                .padding(.top, 4)
                        } else {
                            block(height: 46, radius: 12)
                        }
                    }
                    .padding(16)
                    .background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 20))
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 16)
            .opacity(shimmer ? 0.55 : 0.95)
            .animation(.easeInOut(duration: 0.9).repeatForever(autoreverses: true), value: shimmer)
            .onAppear { shimmer = true }
        }
        .ignoresSafeArea(edges: .bottom)
    }

    private func block(width: CGFloat? = nil, height: CGFloat, radius: CGFloat) -> some View {
        RoundedRectangle(cornerRadius: radius)
            .fill(Color.primary.opacity(0.08))
            .frame(width: width, height: height)
            .frame(maxWidth: width == nil ? .infinity : nil, alignment: .leading)
    }
}

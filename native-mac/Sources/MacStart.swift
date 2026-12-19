import SwiftUI
import AppKit

// MARK: - 启动页 / 全线路不通（与 iOS 同一套视觉，Mac 上沿用）

struct FailView: View {
    @EnvironmentObject private var app: AppModel
    @ObservedObject private var net = NetworkMonitor.shared

    var body: some View {
        ZStack {
            LinearGradient(colors: [Color(red: 0.97, green: 0.98, blue: 1.0), Color.white],
                           startPoint: .top, endPoint: .bottom)
                .ignoresSafeArea()

            VStack(spacing: 18) {
                Image(systemName: net.online ? "wifi.exclamationmark" : "airplane")
                    .font(.system(size: 40, weight: .light))
                    .foregroundStyle(net.online ? AnyShapeStyle(.secondary) : AnyShapeStyle(Color(red: 0.80, green: 0.30, blue: 0.25)))

                VStack(spacing: 6) {
                    Text(net.online ? "连不上核查服务" : "当前没有网络")
                        .font(.system(size: 19, weight: .semibold))
                    Text(net.online ? (app.failReason ?? "请检查网络后重试")
                                    : "已开启飞行模式或未联网，恢复网络后会自动重连")
                        .font(.system(size: 13))
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 28)
                }

                Button {
                    Haptics.medium()
                    app.retry()
                } label: {
                    HStack(spacing: 8) {
                        if app.reconnecting {
                            ProgressView().tint(.white).scaleEffect(0.8)
                            Text("正在重新连接…")
                        } else {
                            Text("重新连接")
                        }
                    }
                    .font(.system(size: 15, weight: .semibold))
                    .padding(.horizontal, 22)
                    .frame(height: 44)
                    .background(Color.accentColor, in: Capsule())
                    .foregroundStyle(.white)
                }
                .buttonStyle(.plain)
                .disabled(app.reconnecting)

                Text("线路由 App 自动优选，无需手动选择")
                    .font(.system(size: 11))
                    .foregroundStyle(.tertiary)
            }
            .padding(.horizontal, 12)
        }
    }
}

/// 纯启动画面：LOGO + 名称（+ 可选加载文案）
struct SplashView: View {
    var caption: String? = nil
    var compact: Bool = false
    @ObservedObject private var net = NetworkMonitor.shared

    private let blue = Color(red: 0.12, green: 0.37, blue: 0.85)

    var body: some View {
        ZStack {
            LinearGradient(colors: [Color(red: 0.97, green: 0.98, blue: 1.0), Color.white],
                           startPoint: .top, endPoint: .bottom)
                .ignoresSafeArea()
            Circle()
                .fill(Color(red: 0.35, green: 0.60, blue: 1.0).opacity(0.13))
                .frame(width: 360, height: 360)
                .blur(radius: 90)
                .offset(x: -120, y: 260)
                .ignoresSafeArea()

            VStack(spacing: compact ? 18 : 22) {
                Group {
                    if let img = NSImage(named: "AppIcon") ?? NSApp.applicationIconImage {
                        Image(nsImage: img)
                            .resizable()
                            .scaledToFit()
                    } else {
                        RoundedRectangle(cornerRadius: 18, style: .continuous)
                            .fill(LinearGradient(colors: [Color(red: 0.30, green: 0.56, blue: 0.95), blue],
                                                 startPoint: .topLeading, endPoint: .bottomTrailing))
                            .overlay(Text("爱查查").font(.system(size: 22, weight: .bold)).foregroundStyle(.white))
                    }
                }
                .frame(width: compact ? 150 : 200)

                if !compact {
                    Text("爱查查")
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundStyle(Color(red: 0.16, green: 0.20, blue: 0.28))
                        .padding(.top, -4)
                }

                if let caption = caption {
                    HStack(spacing: 9) {
                        ProgressView()
                            .controlSize(.small)
                            .tint(blue)
                        Text(caption)
                            .font(.system(size: 13, weight: .medium))
                            .foregroundStyle(Color(red: 0.36, green: 0.41, blue: 0.50))
                    }
                    .padding(.horizontal, 16)
                    .frame(height: 38)
                    .background(Color.white.opacity(0.85), in: Capsule())
                    .overlay(Capsule().strokeBorder(Color(red: 0.86, green: 0.90, blue: 0.98), lineWidth: 0.8))
                }
            }
            .padding(.horizontal, 24)
        }
        .overlay(alignment: .bottom) {
            HStack(spacing: 6) {
                Image(systemName: "network")
                    .font(.system(size: 11, weight: .semibold))
                Text("IPv6")
                    .font(.system(size: 12, weight: .semibold, design: .monospaced))
            }
            .foregroundStyle(net.hasIPv6 ? blue : Color(red: 0.62, green: 0.66, blue: 0.72))
            .padding(.horizontal, 12)
            .frame(height: 26)
            .background(Color.white.opacity(0.75), in: Capsule())
            .overlay(Capsule().strokeBorder(Color(red: 0.86, green: 0.90, blue: 0.98), lineWidth: 0.8))
            .padding(.bottom, 34)
        }
    }
}

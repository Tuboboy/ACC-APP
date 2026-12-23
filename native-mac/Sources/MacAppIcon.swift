import AppKit
import SwiftUI

/// Mac 端 App 图标
///
/// iOS 那几套备用图标是整块方形（180×180、四角不透明，靠 iOS 自己切圆角），
/// 直接丢给 `NSApp.applicationIconImage` 在 Dock 里就是一张直角方图，
/// 和安装包里那张 1024 的 macOS 图标完全不是一回事。
///
/// 这里统一按 macOS 图标网格重排：画布 1024、内容 824、圆角 22.37%、
/// 边缘一道很细的内高光，渲染好后进缓存，选择网格和 Dock 用同一张图。
enum MacAppIcon {

    private static var cache: [String: NSImage] = [:]

    /// 每个选项在 Mac 资源里的图源
    private static func sourceName(_ choice: AppIconChoice) -> String? {
        switch choice {
        case .light:   return "AppIcon"          // 包里自带的 macOS 规范图标，直接用
        case .brand:   return "IconMacBrand"
        case .soft:    return "IconMacSoft"
        case .classic: return "IconMacClassic"
        case .xmas:    return "IconMacBrand"
        case .spring:  return "IconMacClassic"
        }
    }

    /// 取某个选项在 Mac 上真正该显示的图标
    static func image(for choice: AppIconChoice) -> NSImage? {
        let key = choice.rawValue
        if let hit = cache[key] { return hit }
        guard let name = sourceName(choice), let raw = NSImage(named: name) else {
            return NSImage(named: "AppIcon") ?? NSApp.applicationIconImage
        }
        let out = choice == .light ? raw : normalize(raw)
        cache[key] = out
        return out
    }

    /// 把整块方图重新排成 macOS 图标的样子
    private static func normalize(_ src: NSImage) -> NSImage {
        let canvas = 1024
        let side = CGFloat(canvas)
        let content = (side * 824.0 / 1024.0).rounded()
        let inset = ((side - content) / 2).rounded()
        let radius = (content * 0.205).rounded()

        guard let rep = NSBitmapImageRep(bitmapDataPlanes: nil,
                                         pixelsWide: canvas, pixelsHigh: canvas,
                                         bitsPerSample: 8, samplesPerPixel: 4,
                                         hasAlpha: true, isPlanar: false,
                                         colorSpaceName: .deviceRGB,
                                         bytesPerRow: 0, bitsPerPixel: 0),
              let ctx = NSGraphicsContext(bitmapImageRep: rep) else {
            return src
        }
        rep.size = NSSize(width: side, height: side)

        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = ctx
        ctx.imageInterpolation = .high
        ctx.shouldAntialias = true

        let rect = NSRect(x: inset, y: inset, width: content, height: content)
        let shape = NSBezierPath(roundedRect: rect, xRadius: radius, yRadius: radius)
        shape.addClip()
        src.draw(in: rect, from: .zero, operation: .sourceOver, fraction: 1,
                 respectFlipped: false, hints: nil)

        // 顶部一层极淡高光，避免整块纯色看着发死（系统图标也有这层）
        if let gloss = NSGradient(colors: [NSColor.white.withAlphaComponent(0.10),
                                           NSColor.white.withAlphaComponent(0.0)]) {
            gloss.draw(in: NSBezierPath(rect: NSRect(x: inset,
                                                    y: rect.midY,
                                                    width: content,
                                                    height: content / 2)),
                       angle: -90)
        }

        // 贴边一道 1pt 白色内描边，边缘更利落
        let edge = NSBezierPath(roundedRect: rect.insetBy(dx: 1, dy: 1),
                                xRadius: radius - 1, yRadius: radius - 1)
        edge.lineWidth = 2
        NSColor.white.withAlphaComponent(0.16).setStroke()
        edge.stroke()

        ctx.flushGraphics()
        NSGraphicsContext.restoreGraphicsState()

        let out = NSImage(size: NSSize(width: side, height: side))
        out.addRepresentation(rep)
        return out
    }

    /// 换 Dock 图标：内存图标 + 包图标一起换
    static func apply(_ choice: AppIconChoice) {
        guard let img = image(for: choice) else { return }
        NSApp.applicationIconImage = img
        persist(img, choice: choice)
    }

    /// 「启动中」那几秒 Dock 用的是包图标（LaunchServices 侧读的），不会读 applicationIconImage，
    /// 只设内存图标就会出现「启动是浅色玻璃图标 → 进软件跳成蓝色」。
    /// 所以把同一张图写回 .app 的自定义图标（Icon\r + FinderInfo），让启动图标与运行图标一致。
    private static func persist(_ img: NSImage, choice: AppIconChoice) {
        let path = Bundle.main.bundlePath
        guard path.hasSuffix(".app") else { return }
        // 记「选项 + 包路径 + 构建号」：换了安装位置或重装新版本后要重新写一次
        let build = (Bundle.main.infoDictionary?["CFBundleVersion"] as? String) ?? ""
        let stamp = choice.rawValue + "|" + path + "|" + build
        let applied = UserDefaults.standard.string(forKey: "acc.appIconApplied") ?? ""
        if applied == stamp { return }   // 同一套已经写过，别每次启动都写盘
        if NSWorkspace.shared.setIcon(img, forFile: path, options: []) {
            UserDefaults.standard.set(stamp, forKey: "acc.appIconApplied")
        }
    }

    #if DEBUG
    /// 调试用：把四套图标并排画出来，核对圆角/留白是否一致（-iconDump 启动参数触发）
    static func dumpPreview(to path: String) {
        let choices: [AppIconChoice] = [.light, .brand, .soft, .classic]
        let tile: CGFloat = 240, pad: CGFloat = 40
        let width = tile * CGFloat(choices.count) + pad * CGFloat(choices.count + 1)
        let height = tile + pad * 2
        guard let rep = NSBitmapImageRep(bitmapDataPlanes: nil,
                                         pixelsWide: Int(width), pixelsHigh: Int(height),
                                         bitsPerSample: 8, samplesPerPixel: 4,
                                         hasAlpha: true, isPlanar: false,
                                         colorSpaceName: .deviceRGB,
                                         bytesPerRow: 0, bitsPerPixel: 0),
              let ctx = NSGraphicsContext(bitmapImageRep: rep) else { return }
        rep.size = NSSize(width: width, height: height)
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = ctx
        NSColor(white: 0.93, alpha: 1).setFill()
        NSRect(x: 0, y: 0, width: width, height: height).fill()
        var x = pad
        for choice in choices {
            image(for: choice)?.draw(in: NSRect(x: x, y: pad, width: tile, height: tile))
            x += tile + pad
        }
        ctx.flushGraphics()
        NSGraphicsContext.restoreGraphicsState()
        try? rep.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: path))
    }
    #endif
}

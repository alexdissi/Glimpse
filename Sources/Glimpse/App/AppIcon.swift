import AppKit
import SwiftUI

extension Color {
    static let brand = Color(nsColor: .brand)
}

extension NSColor {
    static let brand = NSColor(srgbRed: 79 / 255, green: 107 / 255, blue: 1, alpha: 1)

    fileprivate convenience init(hex: UInt32) {
        self.init(
            srgbRed: CGFloat((hex >> 16) & 0xFF) / 255,
            green: CGFloat((hex >> 8) & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255,
            alpha: 1
        )
    }
}

enum AppIconStyle: String, CaseIterable, Identifiable {
    case classic, daylight, electric, ink, aurora, paper

    var id: String { rawValue }

    var title: String {
        switch self {
        case .classic: "Classic"
        case .daylight: "Daylight"
        case .electric: "Electric"
        case .ink: "Ink"
        case .aurora: "Aurora"
        case .paper: "Paper"
        }
    }

    fileprivate var tile: (top: NSColor, bottom: NSColor) {
        switch self {
        case .classic: (NSColor(hex: 0x2B2D33), NSColor(hex: 0x0D0E10))
        case .daylight: (NSColor(hex: 0xFFFFFF), NSColor(hex: 0xE9EAEE))
        case .electric: (NSColor(hex: 0x7088FF), NSColor(hex: 0x3F58F0))
        case .ink: (NSColor(hex: 0x0A0A0B), NSColor(hex: 0x000000))
        case .aurora: (NSColor(hex: 0x6A7DFF), NSColor(hex: 0xA35CFF))
        case .paper: (NSColor(hex: 0xF6F3EC), NSColor(hex: 0xE8E3D6))
        }
    }

    fileprivate var mark: NSColor {
        switch self {
        case .daylight: NSColor(hex: 0x0F1011)
        case .paper: NSColor(hex: 0x1D1D1F)
        default: .white
        }
    }

    fileprivate var lowerMark: NSColor {
        switch self {
        case .ink, .paper: .brand
        default: mark.withAlphaComponent(0.38)
        }
    }
}

@MainActor
enum AppIcon {
    private static var cache: [AppIconStyle: NSImage] = [:]

    static func image(_ style: AppIconStyle) -> NSImage {
        if let image = cache[style] { return image }
        let image = NSImage(size: CGSize(width: 512, height: 512))
        for pixels in [64, 256, 1024] {
            if let cgImage = render(style, pixels: pixels) {
                let rep = NSBitmapImageRep(cgImage: cgImage)
                rep.size = image.size
                image.addRepresentation(rep)
            }
        }
        cache[style] = image
        return image
    }

    static func apply(_ style: AppIconStyle) {
        let image = style == .classic ? nil : image(style)
        NSApp.applicationIconImage = image
        let bundle = Bundle.main.bundlePath
        guard bundle.hasSuffix(".app"), FileManager.default.isWritableFile(atPath: bundle) else { return }
        NSWorkspace.shared.setIcon(image, forFile: bundle, options: [])
    }

    static let menuBar: NSImage = {
        let image = NSImage(size: CGSize(width: 18, height: 18), flipped: false) { rect in
            guard let context = NSGraphicsContext.current?.cgContext else { return false }
            let side: CGFloat = 14
            let square = CGRect(x: rect.midX - side / 2, y: rect.midY - side / 2, width: side, height: side)
            drawSplit(in: context, square: square, upper: NSColor.black.cgColor, lower: NSColor.black.withAlphaComponent(0.4).cgColor)
            return true
        }
        image.isTemplate = true
        return image
    }()

    static func render(_ style: AppIconStyle, pixels: Int) -> CGImage? {
        let size = CGFloat(pixels)
        guard let context = CGContext(
            data: nil, width: pixels, height: pixels, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return nil }
        let inset = size * 100 / 1024
        let tile = CGRect(x: inset, y: inset, width: size - inset * 2, height: size - inset * 2)
        let radius = tile.width * 0.2237
        let shape = CGPath(roundedRect: tile, cornerWidth: radius, cornerHeight: radius, transform: nil)
        let space = CGColorSpace(name: CGColorSpace.sRGB)

        context.saveGState()
        context.setShadow(offset: CGSize(width: 0, height: -size * 0.01), blur: size * 0.025, color: NSColor.black.withAlphaComponent(0.28).cgColor)
        context.addPath(shape)
        context.setFillColor(style.tile.bottom.cgColor)
        context.fillPath()
        context.restoreGState()

        context.saveGState()
        context.addPath(shape)
        context.clip()
        let fill = CGGradient(colorsSpace: space, colors: [style.tile.top.cgColor, style.tile.bottom.cgColor] as CFArray, locations: [0, 1])!
        context.drawLinearGradient(fill, start: CGPoint(x: tile.midX, y: tile.maxY), end: CGPoint(x: tile.midX, y: tile.minY), options: [])
        let shine = CGGradient(
            colorsSpace: space,
            colors: [NSColor.white.withAlphaComponent(0.14).cgColor, NSColor.white.withAlphaComponent(0).cgColor] as CFArray,
            locations: [0, 1]
        )!
        context.drawLinearGradient(shine, start: CGPoint(x: tile.midX, y: tile.maxY), end: CGPoint(x: tile.midX, y: tile.midY), options: [])
        context.restoreGState()

        context.addPath(shape)
        context.setStrokeColor(NSColor(white: 0.5, alpha: 0.22).cgColor)
        context.setLineWidth(max(1, size * 0.002))
        context.strokePath()

        let side = tile.width * 0.4624
        let square = CGRect(x: tile.midX - side / 2, y: tile.midY - side / 2, width: side, height: side)
        drawSplit(in: context, square: square, upper: style.mark.cgColor, lower: style.lowerMark.cgColor)
        return context.makeImage()
    }

    static func drawSplit(in context: CGContext, square: CGRect, upper: CGColor, lower: CGColor) {
        let side = square.width
        func point(_ u: CGFloat, _ v: CGFloat) -> CGPoint {
            CGPoint(x: square.minX + u * side, y: square.maxY - v * side)
        }
        context.saveGState()
        context.addPath(CGPath(roundedRect: square, cornerWidth: side * 0.25, cornerHeight: side * 0.25, transform: nil))
        context.clip()
        context.setFillColor(upper)
        context.addLines(between: [point(-0.1, -0.1), point(1.026, -0.1), point(-0.1, 1.026)])
        context.fillPath()
        context.setFillColor(lower)
        context.addLines(between: [point(1.174, -0.1), point(1.1, 1.1), point(-0.1, 1.174)])
        context.fillPath()
        context.restoreGState()
    }
}

import AppKit
import CoreImage

struct MeshBlob: Equatable {
    var color: NSColor
    var center: CGPoint
    var radius: CGFloat
}

enum PatternKind: String, Equatable {
    case polka, grid, stripes, checker, confetti, memphis, sunburst, waves, halftone, rings
}

enum BackgroundKind: Equatable {
    case none
    case linear([NSColor], angle: CGFloat)
    case radial([NSColor])
    case mesh(base: NSColor, blobs: [MeshBlob])
    case pattern(PatternKind, background: NSColor, palette: [NSColor])
}

enum BackgroundCategory: String, CaseIterable, Identifiable {
    case gradients = "Gradients"
    case mesh = "Mesh"
    case patterns = "Patterns"
    case plain = "Plain"

    var id: String { rawValue }
}

struct BackgroundPreset: Identifiable, Equatable {
    let id: String
    let category: BackgroundCategory
    let kind: BackgroundKind
}

func hex(_ value: Int, _ alpha: CGFloat = 1) -> NSColor {
    NSColor(
        srgbRed: CGFloat((value >> 16) & 0xFF) / 255, green: CGFloat((value >> 8) & 0xFF) / 255,
        blue: CGFloat(value & 0xFF) / 255, alpha: alpha
    )
}

extension BackgroundPreset {
    private static func blob(_ color: Int, _ x: CGFloat, _ y: CGFloat, _ radius: CGFloat) -> MeshBlob {
        MeshBlob(color: hex(color), center: CGPoint(x: x, y: y), radius: radius)
    }

    static let all: [BackgroundPreset] = gradients + meshes + patterns + plain

    static let gradients: [BackgroundPreset] = [
        .init(id: "Sunrise", category: .gradients, kind: .linear([hex(0xFF5F6D), hex(0xFFC371)], angle: 135)),
        .init(id: "Lagoon", category: .gradients, kind: .linear([hex(0x43CEA2), hex(0x185A9D)], angle: 135)),
        .init(id: "Ember", category: .gradients, kind: .linear([hex(0xF12711), hex(0xF5AF19)], angle: 160)),
        .init(id: "Lime Soda", category: .gradients, kind: .linear([hex(0xD4FC79), hex(0x96E6A1)], angle: 120)),
        .init(id: "Electric", category: .gradients, kind: .linear([hex(0x00F5A0), hex(0x00D9F5)], angle: 100)),
        .init(id: "Blush", category: .gradients, kind: .linear([hex(0xFBD3E9), hex(0xBB377D)], angle: 145)),
        .init(id: "Tropic", category: .gradients, kind: .linear([hex(0xFFE259), hex(0xFFA751), hex(0xFF4E50)], angle: 135)),
        .init(id: "Deep Sea", category: .gradients, kind: .linear([hex(0x2E3192), hex(0x1BFFFF)], angle: 135)),
        .init(id: "Arctic", category: .gradients, kind: .linear([hex(0xE0EAFC), hex(0xCFDEF3)], angle: 180)),
        .init(id: "Steel", category: .gradients, kind: .linear([hex(0xBDC3C7), hex(0x2C3E50)], angle: 160)),
        .init(id: "Midnight", category: .gradients, kind: .linear([hex(0x232526), hex(0x414345)], angle: 135)),
        .init(id: "Spotlight", category: .gradients, kind: .radial([hex(0x3A3A3C), hex(0x0A0A0A)])),
        .init(id: "Glow", category: .gradients, kind: .radial([hex(0xFFF6D6), hex(0xFFB347)])),
        .init(id: "Pool", category: .gradients, kind: .radial([hex(0xB8F2FF), hex(0x0078B4)])),
        .init(id: "Bubblegum", category: .gradients, kind: .linear([hex(0xFF9A9E), hex(0xFECFEF), hex(0xA1C4FD)], angle: 120)),
    ]

    static let meshes: [BackgroundPreset] = [
        .init(id: "Aurora", category: .mesh, kind: .mesh(base: hex(0x07111F), blobs: [
            blob(0x00E0B0, 0.15, 0.25, 0.65), blob(0x2D6BFF, 0.85, 0.2, 0.6), blob(0x00FF87, 0.55, 0.9, 0.55), blob(0xFF3CAC, 0.95, 0.85, 0.45),
        ])),
        .init(id: "Candy", category: .mesh, kind: .mesh(base: hex(0xFFE6F2), blobs: [
            blob(0xFF7EB3, 0.1, 0.1, 0.7), blob(0xFFE66D, 0.9, 0.2, 0.6), blob(0x7AD7F0, 0.3, 0.95, 0.7), blob(0xB8F3A6, 0.95, 0.9, 0.5),
        ])),
        .init(id: "Sorbet", category: .mesh, kind: .mesh(base: hex(0xFFF1E0), blobs: [
            blob(0xFF9F43, 0.0, 0.3, 0.7), blob(0xFF6B81, 0.8, 0.0, 0.7), blob(0x7BED9F, 0.9, 1.0, 0.65), blob(0xFFD166, 0.3, 1.0, 0.5),
        ])),
        .init(id: "Holo", category: .mesh, kind: .mesh(base: hex(0xEEF3FF), blobs: [
            blob(0x9BF6FF, 0.1, 0.2, 0.6), blob(0xFFC6FF, 0.85, 0.15, 0.6), blob(0xFDFFB6, 0.2, 0.95, 0.6), blob(0xCAFFBF, 0.95, 0.9, 0.55), blob(0xFFADAD, 0.5, 0.5, 0.35),
        ])),
        .init(id: "Acid", category: .mesh, kind: .mesh(base: hex(0x0A0A0A), blobs: [
            blob(0xC6FF00, 0.15, 0.85, 0.6), blob(0xFF2E93, 0.85, 0.15, 0.6), blob(0x00B3FF, 0.9, 0.95, 0.45),
        ])),
        .init(id: "Lava", category: .mesh, kind: .mesh(base: hex(0x1A0500), blobs: [
            blob(0xFF2400, 0.2, 0.8, 0.7), blob(0xFF9500, 0.8, 0.35, 0.6), blob(0xFFE45E, 0.5, 0.05, 0.4),
        ])),
        .init(id: "Forest", category: .mesh, kind: .mesh(base: hex(0x0D2418), blobs: [
            blob(0x2D6A4F, 0.1, 0.1, 0.7), blob(0x95D5B2, 0.9, 0.3, 0.5), blob(0x52B788, 0.4, 1.0, 0.6), blob(0xD8F3DC, 0.95, 0.95, 0.3),
        ])),
        .init(id: "Dusk", category: .mesh, kind: .mesh(base: hex(0x14213D), blobs: [
            blob(0xFCA311, 0.85, 0.9, 0.6), blob(0xE63946, 0.2, 0.95, 0.55), blob(0x457B9D, 0.5, 0.1, 0.7),
        ])),
        .init(id: "Peach Fuzz", category: .mesh, kind: .mesh(base: hex(0xFFE5D4), blobs: [
            blob(0xFFBE98, 0.15, 0.2, 0.7), blob(0xF6A6B2, 0.9, 0.75, 0.6), blob(0xFFF3B0, 0.75, 0.1, 0.45),
        ])),
        .init(id: "Neon Night", category: .mesh, kind: .mesh(base: hex(0x050014), blobs: [
            blob(0x3A86FF, 0.1, 0.8, 0.6), blob(0xFF006E, 0.8, 0.2, 0.55), blob(0xFFBE0B, 0.95, 0.95, 0.35),
        ])),
    ]

    static let patterns: [BackgroundPreset] = [
        .init(id: "Polka", category: .patterns, kind: .pattern(.polka, background: hex(0xFFD84D), palette: [hex(0x1D1D1F)])),
        .init(id: "Memphis", category: .patterns, kind: .pattern(.memphis, background: hex(0xFDF6E3), palette: [hex(0xFF5E5B), hex(0x00CECB), hex(0xFFED66), hex(0x1D1D1F), hex(0x5B5BD6)])),
        .init(id: "Confetti", category: .patterns, kind: .pattern(.confetti, background: hex(0x1D1D1F), palette: [hex(0xFF595E), hex(0xFFCA3A), hex(0x8AC926), hex(0x1982C4), hex(0xFF8FD8)])),
        .init(id: "Sunburst", category: .patterns, kind: .pattern(.sunburst, background: hex(0xFFB000), palette: [hex(0xFF8A00)])),
        .init(id: "Waves", category: .patterns, kind: .pattern(.waves, background: hex(0xCAF0F8), palette: [hex(0x90E0EF), hex(0x00B4D8), hex(0x0077B6), hex(0x03045E)])),
        .init(id: "Halftone", category: .patterns, kind: .pattern(.halftone, background: hex(0xFF4D6D), palette: [hex(0xFFFFFF, 0.55)])),
        .init(id: "Blueprint", category: .patterns, kind: .pattern(.grid, background: hex(0x1E4E8C), palette: [hex(0xFFFFFF, 0.18)])),
        .init(id: "Notebook", category: .patterns, kind: .pattern(.grid, background: hex(0xFAFAF5), palette: [hex(0x2B6CB0, 0.14)])),
        .init(id: "Candy Stripe", category: .patterns, kind: .pattern(.stripes, background: hex(0xFF6B6B), palette: [hex(0xFFFFFF, 0.3)])),
        .init(id: "Checkers", category: .patterns, kind: .pattern(.checker, background: hex(0x161618), palette: [hex(0x2A2A2E)])),
        .init(id: "Retro Rings", category: .patterns, kind: .pattern(.rings, background: hex(0xF4E1C1), palette: [hex(0xE76F51), hex(0xF4A261), hex(0xE9C46A), hex(0x2A9D8F), hex(0x264653)])),
        .init(id: "Lime Dots", category: .patterns, kind: .pattern(.polka, background: hex(0x101010), palette: [hex(0xC6FF00)])),
    ]

    static let plain: [BackgroundPreset] = [
        .init(id: "White", category: .plain, kind: .linear([hex(0xFFFFFF), hex(0xF2F2F4)], angle: 180)),
        .init(id: "Paper", category: .plain, kind: .linear([hex(0xF6F1E7), hex(0xEDE5D6)], angle: 180)),
        .init(id: "Graphite", category: .plain, kind: .linear([hex(0x3A3A3C), hex(0x1C1C1E)], angle: 180)),
        .init(id: "Black", category: .plain, kind: .linear([hex(0x000000), hex(0x000000)], angle: 180)),
        .init(id: "None", category: .plain, kind: .none),
    ]

    static func shuffled() -> BackgroundPreset {
        var generator = SystemRandomNumberGenerator()
        let hue = CGFloat.random(in: 0...1, using: &generator)
        let dark = Bool.random(using: &generator)
        let scheme = Int.random(in: 0..<3, using: &generator)
        let offsets: [CGFloat] = scheme == 0 ? [0, 0.08, 0.16, 0.5] : (scheme == 1 ? [0, 0.33, 0.66, 0.15] : [0, 0.5, 0.1, 0.6])
        func color(_ offset: CGFloat) -> NSColor {
            NSColor(
                hue: (hue + offset).truncatingRemainder(dividingBy: 1),
                saturation: CGFloat.random(in: 0.55...0.95, using: &generator),
                brightness: dark ? CGFloat.random(in: 0.7...1, using: &generator) : CGFloat.random(in: 0.85...1, using: &generator),
                alpha: 1
            )
        }
        let base = dark
            ? NSColor(hue: hue, saturation: 0.6, brightness: 0.08, alpha: 1)
            : NSColor(hue: hue, saturation: 0.12, brightness: 0.98, alpha: 1)
        let blobs = offsets.map { offset in
            MeshBlob(
                color: color(offset),
                center: CGPoint(x: CGFloat.random(in: 0...1, using: &generator), y: CGFloat.random(in: 0...1, using: &generator)),
                radius: CGFloat.random(in: 0.35...0.75, using: &generator)
            )
        }
        return BackgroundPreset(id: "Shuffle \(UUID().uuidString.prefix(6))", category: .mesh, kind: .mesh(base: base, blobs: blobs))
    }
}

enum BackgroundPainter {
    static func paint(_ kind: BackgroundKind, in context: CGContext, rect: CGRect, seed: UInt64 = 7) {
        context.saveGState()
        defer { context.restoreGState() }
        context.clip(to: rect)
        let space = CGColorSpace(name: CGColorSpace.sRGB)
        switch kind {
        case .none:
            break

        case .linear(let colors, let angle):
            guard let gradient = CGGradient(colorsSpace: space, colors: colors.map(\.cgColor) as CFArray, locations: nil) else { return }
            let radians = angle * .pi / 180
            let half = hypot(rect.width, rect.height) / 2
            let direction = CGPoint(x: sin(radians) * half, y: -cos(radians) * half)
            context.drawLinearGradient(
                gradient,
                start: CGPoint(x: rect.midX - direction.x, y: rect.midY - direction.y),
                end: CGPoint(x: rect.midX + direction.x, y: rect.midY + direction.y),
                options: [.drawsBeforeStartLocation, .drawsAfterEndLocation]
            )

        case .radial(let colors):
            guard let gradient = CGGradient(colorsSpace: space, colors: colors.map(\.cgColor) as CFArray, locations: nil) else { return }
            context.drawRadialGradient(
                gradient, startCenter: CGPoint(x: rect.midX, y: rect.midY), startRadius: 0,
                endCenter: CGPoint(x: rect.midX, y: rect.midY), endRadius: hypot(rect.width, rect.height) / 2,
                options: [.drawsAfterEndLocation]
            )

        case .mesh(let base, let blobs):
            context.setFillColor(base.cgColor)
            context.fill(rect)
            let longest = max(rect.width, rect.height)
            for blob in blobs {
                let center = CGPoint(x: rect.minX + blob.center.x * rect.width, y: rect.maxY - blob.center.y * rect.height)
                let colors = [blob.color.withAlphaComponent(0.82), blob.color.withAlphaComponent(0.5), blob.color.withAlphaComponent(0.16), blob.color.withAlphaComponent(0)]
                guard let gradient = CGGradient(colorsSpace: space, colors: colors.map(\.cgColor) as CFArray, locations: [0, 0.4, 0.75, 1]) else { continue }
                context.drawRadialGradient(
                    gradient, startCenter: center, startRadius: 0, endCenter: center,
                    endRadius: blob.radius * longest, options: []
                )
            }

        case .pattern(let pattern, let background, let palette):
            context.setFillColor(background.cgColor)
            context.fill(rect)
            var generator = SeededRandom(seed: seed)
            drawPattern(pattern, palette: palette, in: context, rect: rect, random: &generator)
        }
    }

    private static func drawPattern(_ pattern: PatternKind, palette: [NSColor], in context: CGContext, rect: CGRect, random: inout SeededRandom) {
        let longest = max(rect.width, rect.height)
        let primary = palette.first ?? .black
        switch pattern {
        case .polka:
            let spacing = longest / 22
            let radius = spacing * 0.22
            context.setFillColor(primary.cgColor)
            var row = 0
            for y in stride(from: rect.minY, through: rect.maxY + spacing, by: spacing) {
                let shift = row.isMultiple(of: 2) ? 0 : spacing / 2
                for x in stride(from: rect.minX - spacing, through: rect.maxX + spacing, by: spacing) {
                    context.fillEllipse(in: CGRect(x: x + shift - radius, y: y - radius, width: radius * 2, height: radius * 2))
                }
                row += 1
            }

        case .grid:
            let spacing = longest / 30
            context.setStrokeColor(primary.cgColor)
            context.setLineWidth(max(1, longest / 1400))
            for x in stride(from: rect.minX, through: rect.maxX, by: spacing) {
                context.move(to: CGPoint(x: x, y: rect.minY))
                context.addLine(to: CGPoint(x: x, y: rect.maxY))
            }
            for y in stride(from: rect.minY, through: rect.maxY, by: spacing) {
                context.move(to: CGPoint(x: rect.minX, y: y))
                context.addLine(to: CGPoint(x: rect.maxX, y: y))
            }
            context.strokePath()
            context.setLineWidth(max(1.5, longest / 700))
            for x in stride(from: rect.minX, through: rect.maxX, by: spacing * 5) {
                context.move(to: CGPoint(x: x, y: rect.minY))
                context.addLine(to: CGPoint(x: x, y: rect.maxY))
            }
            for y in stride(from: rect.minY, through: rect.maxY, by: spacing * 5) {
                context.move(to: CGPoint(x: rect.minX, y: y))
                context.addLine(to: CGPoint(x: rect.maxX, y: y))
            }
            context.strokePath()

        case .stripes:
            let width = longest / 26
            context.setFillColor(primary.cgColor)
            for offset in stride(from: -rect.height, through: rect.width + rect.height, by: width * 2) {
                let path = CGMutablePath()
                path.move(to: CGPoint(x: rect.minX + offset, y: rect.minY))
                path.addLine(to: CGPoint(x: rect.minX + offset + width, y: rect.minY))
                path.addLine(to: CGPoint(x: rect.minX + offset + width + rect.height, y: rect.maxY))
                path.addLine(to: CGPoint(x: rect.minX + offset + rect.height, y: rect.maxY))
                path.closeSubpath()
                context.addPath(path)
            }
            context.fillPath()

        case .checker:
            let size = longest / 16
            context.setFillColor(primary.cgColor)
            var column = 0
            for x in stride(from: rect.minX, to: rect.maxX, by: size) {
                var row = 0
                for y in stride(from: rect.minY, to: rect.maxY, by: size) {
                    if (row + column).isMultiple(of: 2) { context.fill(CGRect(x: x, y: y, width: size, height: size)) }
                    row += 1
                }
                column += 1
            }

        case .confetti, .memphis:
            let count = pattern == .confetti ? 170 : 70
            let unit = longest / (pattern == .confetti ? 70 : 28)
            for _ in 0..<count {
                let color = palette[Int(random.next() % UInt64(max(palette.count, 1)))]
                let center = CGPoint(x: rect.minX + random.unit() * rect.width, y: rect.minY + random.unit() * rect.height)
                let size = unit * (0.6 + random.unit() * 0.9)
                context.saveGState()
                context.translateBy(x: center.x, y: center.y)
                context.rotate(by: random.unit() * .pi * 2)
                context.setFillColor(color.cgColor)
                context.setStrokeColor(color.cgColor)
                context.setLineWidth(size * 0.22)
                context.setLineCap(.round)
                context.setLineJoin(.round)
                switch random.next() % 4 {
                case 0:
                    context.fill(CGRect(x: -size / 2, y: -size / 5, width: size, height: size * 0.4))
                case 1:
                    context.fillEllipse(in: CGRect(x: -size / 3, y: -size / 3, width: size * 0.66, height: size * 0.66))
                case 2:
                    let path = CGMutablePath()
                    path.move(to: CGPoint(x: 0, y: size / 2))
                    path.addLine(to: CGPoint(x: size / 2, y: -size / 2))
                    path.addLine(to: CGPoint(x: -size / 2, y: -size / 2))
                    path.closeSubpath()
                    context.addPath(path)
                    if pattern == .memphis { context.strokePath() } else { context.fillPath() }
                default:
                    let path = CGMutablePath()
                    path.move(to: CGPoint(x: -size, y: 0))
                    for step in 1...4 {
                        let x = -size + CGFloat(step) * size / 2
                        path.addQuadCurve(to: CGPoint(x: x, y: 0), control: CGPoint(x: x - size / 4, y: step.isMultiple(of: 2) ? -size / 3 : size / 3))
                    }
                    context.addPath(path)
                    context.strokePath()
                }
                context.restoreGState()
            }

        case .sunburst:
            let center = CGPoint(x: rect.midX, y: rect.minY - rect.height * 0.1)
            let radius = hypot(rect.width, rect.height) * 1.2
            let rays = 28
            context.setFillColor(primary.cgColor)
            for index in stride(from: 0, to: rays, by: 2) {
                let start = CGFloat(index) / CGFloat(rays) * .pi * 2
                let end = CGFloat(index + 1) / CGFloat(rays) * .pi * 2
                context.move(to: center)
                context.addArc(center: center, radius: radius, startAngle: start, endAngle: end, clockwise: false)
                context.closePath()
            }
            context.fillPath()

        case .waves:
            let bands = palette.count
            let amplitude = rect.height / 22
            for (index, color) in palette.enumerated() {
                let baseline = rect.maxY - rect.height * CGFloat(index + 1) / CGFloat(bands + 1)
                let path = CGMutablePath()
                path.move(to: CGPoint(x: rect.minX, y: rect.minY))
                path.addLine(to: CGPoint(x: rect.minX, y: baseline))
                let wavelength = rect.width / 2.5
                let step = max(2, rect.width / 400)
                var x = rect.minX
                let phase = CGFloat(index) * 0.9
                while x <= rect.maxX + step {
                    path.addLine(to: CGPoint(x: x, y: baseline + sin((x - rect.minX) / wavelength * .pi * 2 + phase) * amplitude))
                    x += step
                }
                path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
                path.closeSubpath()
                context.setFillColor(color.cgColor)
                context.addPath(path)
                context.fillPath()
            }

        case .halftone:
            let spacing = longest / 34
            context.setFillColor(primary.cgColor)
            for y in stride(from: rect.minY, through: rect.maxY, by: spacing) {
                for x in stride(from: rect.minX, through: rect.maxX, by: spacing) {
                    let t = ((x - rect.minX) / rect.width + (y - rect.minY) / rect.height) / 2
                    let radius = spacing * 0.48 * t
                    guard radius > 0.3 else { continue }
                    context.fillEllipse(in: CGRect(x: x - radius, y: y - radius, width: radius * 2, height: radius * 2))
                }
            }

        case .rings:
            let center = CGPoint(x: rect.maxX, y: rect.minY)
            let step = longest / 14
            var radius = hypot(rect.width, rect.height)
            var index = 0
            while radius > 0 {
                context.setFillColor(palette[index % palette.count].cgColor)
                context.fillEllipse(in: CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2))
                radius -= step
                index += 1
            }
        }
    }

    private static let grainTile: CGImage? = {
        let size = 192
        var pixels = [UInt8](repeating: 0, count: size * size * 4)
        var random = SeededRandom(seed: 42)
        for index in 0..<(size * size) {
            let value = UInt8(random.next() % 256)
            pixels[index * 4] = value
            pixels[index * 4 + 1] = value
            pixels[index * 4 + 2] = value
            pixels[index * 4 + 3] = 255
        }
        guard let provider = CGDataProvider(data: Data(pixels) as CFData) else { return nil }
        return CGImage(
            width: size, height: size, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: size * 4,
            space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.noneSkipLast.rawValue),
            provider: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent
        )
    }()

    static func grain(_ amount: CGFloat, in context: CGContext, rect: CGRect, scale: CGFloat) {
        guard amount > 0, let tile = grainTile else { return }
        context.saveGState()
        context.clip(to: rect)
        context.setBlendMode(.overlay)
        context.setAlpha(amount * 0.45)
        context.interpolationQuality = .none
        let tileSize = CGFloat(tile.width) * max(1, scale)
        context.draw(tile, in: CGRect(x: rect.minX, y: rect.minY, width: tileSize, height: tileSize), byTiling: true)
        context.restoreGState()
    }

    @MainActor private static var swatchCache: [String: NSImage] = [:]

    @MainActor
    static func swatch(_ preset: BackgroundPreset, size: CGFloat = 104) -> NSImage? {
        if let cached = swatchCache[preset.id] { return cached }
        let pixels = Int(size)
        guard let context = CGContext(
            data: nil, width: pixels, height: pixels, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpace(name: CGColorSpace.sRGB)!,
            bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue
        ) else { return nil }
        let full = CGRect(x: 0, y: 0, width: size, height: size)
        context.clip(to: full)
        paint(preset.kind, in: context, rect: CGRect(x: -size * 0.3, y: 0, width: size * 1.6, height: size))
        guard let image = context.makeImage() else { return nil }
        let result = NSImage(cgImage: image, size: NSSize(width: size / 2, height: size / 2))
        swatchCache[preset.id] = result
        return result
    }
}

struct SeededRandom: RandomNumberGenerator {
    private var state: UInt64

    init(seed: UInt64) {
        state = seed &+ 0x9E37_79B9_7F4A_7C15
    }

    mutating func next() -> UInt64 {
        state = state &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
        var value = state
        value = (value ^ (value >> 30)) &* 0xBF58_476D_1CE4_E5B9
        value = (value ^ (value >> 27)) &* 0x94D0_49BB_1331_11EB
        return value ^ (value >> 31)
    }

    mutating func unit() -> CGFloat {
        CGFloat(next() % 10_000) / 10_000
    }
}

import AppKit

let output = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
try? FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)

func color(_ hex: UInt32, _ alpha: CGFloat = 1) -> CGColor {
    NSColor(srgbRed: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255, blue: CGFloat(hex & 0xFF) / 255, alpha: alpha).cgColor
}

func render(_ pixels: Int) -> Data? {
    let size = CGFloat(pixels)
    let space = CGColorSpace(name: CGColorSpace.sRGB)!
    guard let context = CGContext(
        data: nil, width: pixels, height: pixels, bitsPerComponent: 8, bytesPerRow: 0,
        space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
    ) else { return nil }
    let inset = size * 100 / 1024
    let tile = CGRect(x: inset, y: inset, width: size - inset * 2, height: size - inset * 2)
    let radius = tile.width * 0.2237
    let shape = CGPath(roundedRect: tile, cornerWidth: radius, cornerHeight: radius, transform: nil)

    context.saveGState()
    context.setShadow(offset: CGSize(width: 0, height: -size * 0.01), blur: size * 0.025, color: color(0x000000, 0.28))
    context.addPath(shape)
    context.setFillColor(color(0x0D0E10))
    context.fillPath()
    context.restoreGState()

    context.saveGState()
    context.addPath(shape)
    context.clip()
    let fill = CGGradient(colorsSpace: space, colors: [color(0x2B2D33), color(0x0D0E10)] as CFArray, locations: [0, 1])!
    context.drawLinearGradient(fill, start: CGPoint(x: tile.midX, y: tile.maxY), end: CGPoint(x: tile.midX, y: tile.minY), options: [])
    let shine = CGGradient(colorsSpace: space, colors: [color(0xFFFFFF, 0.14), color(0xFFFFFF, 0)] as CFArray, locations: [0, 1])!
    context.drawLinearGradient(shine, start: CGPoint(x: tile.midX, y: tile.maxY), end: CGPoint(x: tile.midX, y: tile.midY), options: [])
    context.restoreGState()

    context.addPath(shape)
    context.setStrokeColor(color(0x808080, 0.22))
    context.setLineWidth(max(1, size * 0.002))
    context.strokePath()

    let side = tile.width * 0.4624
    let square = CGRect(x: tile.midX - side / 2, y: tile.midY - side / 2, width: side, height: side)
    func point(_ u: CGFloat, _ v: CGFloat) -> CGPoint { CGPoint(x: square.minX + u * side, y: square.maxY - v * side) }
    context.addPath(CGPath(roundedRect: square, cornerWidth: side * 0.25, cornerHeight: side * 0.25, transform: nil))
    context.clip()
    context.setFillColor(color(0xFFFFFF))
    context.addLines(between: [point(-0.1, -0.1), point(1.026, -0.1), point(-0.1, 1.026)])
    context.fillPath()
    context.setFillColor(color(0xFFFFFF, 0.38))
    context.addLines(between: [point(1.174, -0.1), point(1.1, 1.1), point(-0.1, 1.174)])
    context.fillPath()

    guard let image = context.makeImage() else { return nil }
    return NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])
}

for base in [16, 32, 128, 256, 512] {
    for scale in [1, 2] {
        let name = scale == 1 ? "icon_\(base)x\(base).png" : "icon_\(base)x\(base)@2x.png"
        try render(base * scale)?.write(to: output.appendingPathComponent(name))
    }
}

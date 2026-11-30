import AppKit
import CoreImage
import GlimpseCore
import Observation

enum EditorTool: String, CaseIterable, Identifiable {
    case select, arrow, rectangle, highlight, text, step, pen, pixelate

    var id: String { rawValue }

    var symbol: String {
        switch self {
        case .select: "cursorarrow"
        case .arrow: "arrow.up.right"
        case .rectangle: "rectangle"
        case .highlight: "highlighter"
        case .text: "textformat"
        case .step: "1.circle"
        case .pen: "scribble"
        case .pixelate: "checkerboard.rectangle"
        }
    }

    var title: String {
        switch self {
        case .select: "Select"
        case .arrow: "Arrow"
        case .rectangle: "Box"
        case .highlight: "Highlight"
        case .text: "Text"
        case .step: "Steps"
        case .pen: "Pen"
        case .pixelate: "Pixelate"
        }
    }

    var key: Character {
        switch self {
        case .select: "v"
        case .arrow: "a"
        case .rectangle: "r"
        case .highlight: "h"
        case .text: "t"
        case .step: "n"
        case .pen: "p"
        case .pixelate: "b"
        }
    }
}

struct Annotation: Identifiable, Equatable {
    enum Kind: Equatable {
        case arrow(CGPoint, CGPoint)
        case rectangle(CGRect)
        case highlight([CGRect])
        case text(CGPoint, String)
        case step(CGPoint, Int)
        case pen([CGPoint])
        case pixelate(CGRect)
    }

    var id = UUID()
    var kind: Kind
    var color: NSColor
    var width: CGFloat
    var fontSize: CGFloat

    var bounds: CGRect {
        switch kind {
        case .arrow(let start, let end):
            return CGRect(x: min(start.x, end.x), y: min(start.y, end.y), width: abs(end.x - start.x), height: abs(end.y - start.y))
                .insetBy(dx: -width * 2, dy: -width * 2)
        case .rectangle(let rect), .pixelate(let rect):
            return rect.insetBy(dx: -width, dy: -width)
        case .highlight(let rects):
            return rects.reduce(CGRect.null) { $0.union($1) }
        case .text(let origin, let string):
            let size = (string as NSString).size(withAttributes: [.font: NSFont.systemFont(ofSize: fontSize, weight: .bold)])
            return CGRect(origin: origin, size: size).insetBy(dx: -4, dy: -4)
        case .step(let center, _):
            let radius = AnnotationRenderer.stepRadius(width)
            return CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2)
        case .pen(let points):
            guard let first = points.first else { return .null }
            return points.reduce(CGRect(origin: first, size: .zero)) { $0.union(CGRect(origin: $1, size: .zero)) }
                .insetBy(dx: -width, dy: -width)
        }
    }

    func moved(by delta: CGSize) -> Annotation {
        var copy = self
        func shift(_ point: CGPoint) -> CGPoint { CGPoint(x: point.x + delta.width, y: point.y + delta.height) }
        func shift(_ rect: CGRect) -> CGRect { rect.offsetBy(dx: delta.width, dy: delta.height) }
        switch kind {
        case .arrow(let start, let end): copy.kind = .arrow(shift(start), shift(end))
        case .rectangle(let rect): copy.kind = .rectangle(shift(rect))
        case .pixelate(let rect): copy.kind = .pixelate(shift(rect))
        case .highlight(let rects): copy.kind = .highlight(rects.map(shift))
        case .text(let origin, let string): copy.kind = .text(shift(origin), string)
        case .step(let center, let number): copy.kind = .step(shift(center), number)
        case .pen(let points): copy.kind = .pen(points.map(shift))
        }
        return copy
    }
}

@MainActor
@Observable
final class EditorDocument {
    let shot: Shot
    private(set) var image: CGImage
    var words: [TextBox] = []
    private(set) var annotations: [Annotation] = []
    var tool: EditorTool = .arrow { didSet { if tool != .select { selectedID = nil } } }
    var color: NSColor = .systemRed {
        didSet {
            guard let selectedID, let index = annotations.firstIndex(where: { $0.id == selectedID }) else { return }
            var updated = annotations
            updated[index].color = color
            commit(updated)
        }
    }
    var weight: CGFloat = 1
    var selectedID: UUID?
    var status: String?
    private(set) var revision = 0
    @ObservationIgnored let pixelCache = PixelCache()
    @ObservationIgnored private var undoStack: [[Annotation]] = []
    @ObservationIgnored private var redoStack: [[Annotation]] = []
    private(set) var canUndo = false
    private(set) var canRedo = false

    static let palette: [NSColor] = [.systemRed, .systemOrange, .systemYellow, .systemGreen, .systemBlue, .systemPurple, .black, .white]

    init(shot: Shot, image: CGImage) {
        self.shot = shot
        self.image = image
    }

    var baseWidth: CGFloat { max(3, (CGFloat(min(image.width, image.height)) / 220).rounded()) * weight }
    var baseFontSize: CGFloat { max(16, CGFloat(min(image.width, image.height)) / 26) * weight }
    var nextStep: Int {
        (annotations.compactMap { annotation -> Int? in
            if case .step(_, let number) = annotation.kind { return number }
            return nil
        }.max() ?? 0) + 1
    }

    var pixelWords: [CGRect] {
        words.map { Redactor.pixelRect($0.rect, width: image.width, height: image.height) }
    }

    func make(_ kind: Annotation.Kind) -> Annotation {
        Annotation(kind: kind, color: color, width: baseWidth, fontSize: baseFontSize)
    }

    func add(_ annotation: Annotation) {
        commit(annotations + [annotation])
    }

    func replace(_ annotation: Annotation, record: Bool = true) {
        guard let index = annotations.firstIndex(where: { $0.id == annotation.id }) else { return }
        var updated = annotations
        updated[index] = annotation
        if record { commit(updated) } else { annotations = updated; revision += 1 }
    }

    func beginChange() {
        undoStack.append(annotations)
        redoStack.removeAll()
        updateFlags()
    }

    func deleteSelected() {
        guard let selectedID else { return }
        commit(annotations.filter { $0.id != selectedID })
        self.selectedID = nil
    }

    func undo() {
        guard let previous = undoStack.popLast() else { return }
        redoStack.append(annotations)
        annotations = previous
        selectedID = nil
        revision += 1
        updateFlags()
    }

    func redo() {
        guard let next = redoStack.popLast() else { return }
        undoStack.append(annotations)
        annotations = next
        revision += 1
        updateFlags()
    }

    func clear() {
        guard !annotations.isEmpty else { return }
        commit([])
    }

    private func commit(_ updated: [Annotation]) {
        undoStack.append(annotations)
        redoStack.removeAll()
        annotations = updated
        revision += 1
        updateFlags()
    }

    private func updateFlags() {
        canUndo = !undoStack.isEmpty
        canRedo = !redoStack.isEmpty
    }

    func hitTest(_ point: CGPoint) -> Annotation? {
        annotations.reversed().first { $0.bounds.insetBy(dx: -6, dy: -6).contains(point) }
    }

    func render() -> CGImage? {
        let width = image.width, height = image.height
        guard let context = CGContext(
            data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpace(name: CGColorSpace.sRGB)!,
            bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue
        ) else { return nil }
        context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        context.translateBy(x: 0, y: CGFloat(height))
        context.scaleBy(x: 1, y: -1)
        let previous = NSGraphicsContext.current
        NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: true)
        AnnotationRenderer.draw(annotations, base: image, in: context, cache: pixelCache, displayScale: 1)
        NSGraphicsContext.current = previous
        return context.makeImage()
    }

    func flash(_ message: String) {
        status = message
        Task {
            try? await Task.sleep(for: .seconds(1.8))
            if status == message { status = nil }
        }
    }
}

final class PixelCache {
    private var images: [String: CGImage] = [:]
    private let context = CIContext()

    func image(for rect: CGRect, base: CGImage) -> CGImage? {
        let bounded = rect.integral.intersection(CGRect(x: 0, y: 0, width: base.width, height: base.height))
        guard bounded.width >= 2, bounded.height >= 2 else { return nil }
        let key = "\(bounded.minX),\(bounded.minY),\(bounded.width),\(bounded.height)"
        if let cached = images[key] { return cached }
        guard let crop = base.cropping(to: bounded) else { return nil }
        let input = CIImage(cgImage: crop)
        let scale = max(10, min(bounded.width, bounded.height) / 7)
        let output = input.clampedToExtent()
            .applyingFilter("CIPixellate", parameters: [kCIInputScaleKey: scale, kCIInputCenterKey: CIVector(x: 0, y: 0)])
            .cropped(to: input.extent)
        let result = context.createCGImage(output, from: input.extent)
        if images.count > 64 { images.removeAll() }
        images[key] = result
        return result
    }
}

enum AnnotationRenderer {
    static func stepRadius(_ width: CGFloat) -> CGFloat { width * 3 + 9 }

    static func draw(_ annotations: [Annotation], base: CGImage, in context: CGContext, cache: PixelCache, displayScale: CGFloat) {
        for annotation in annotations {
            context.saveGState()
            draw(annotation, base: base, in: context, cache: cache, displayScale: displayScale)
            context.restoreGState()
        }
    }

    private static func shadow(_ context: CGContext, _ width: CGFloat, _ displayScale: CGFloat) {
        context.setShadow(
            offset: CGSize(width: 0, height: -max(1, width * 0.35 * displayScale)),
            blur: max(2, width * 1.1 * displayScale),
            color: NSColor.black.withAlphaComponent(0.32).cgColor
        )
    }

    private static func draw(_ annotation: Annotation, base: CGImage, in context: CGContext, cache: PixelCache, displayScale: CGFloat) {
        let color = annotation.color.cgColor
        let width = annotation.width
        switch annotation.kind {
        case .pixelate(let rect):
            guard let mosaic = cache.image(for: rect, base: base) else { return }
            let bounded = rect.integral.intersection(CGRect(x: 0, y: 0, width: base.width, height: base.height))
            context.translateBy(x: bounded.minX, y: bounded.maxY)
            context.scaleBy(x: 1, y: -1)
            context.interpolationQuality = .none
            context.draw(mosaic, in: CGRect(origin: .zero, size: bounded.size))

        case .highlight(let rects):
            context.setBlendMode(.multiply)
            context.setFillColor(annotation.color.withAlphaComponent(0.42).cgColor)
            for rect in rects {
                let radius = min(5, rect.height * 0.22)
                context.addPath(CGPath(roundedRect: rect, cornerWidth: radius, cornerHeight: radius, transform: nil))
            }
            context.fillPath()

        case .rectangle(let rect):
            shadow(context, width, displayScale)
            context.setStrokeColor(color)
            context.setLineWidth(width)
            context.setLineJoin(.round)
            let radius = width * 1.4
            context.addPath(CGPath(roundedRect: rect, cornerWidth: radius, cornerHeight: radius, transform: nil))
            context.strokePath()

        case .arrow(let start, let end):
            let length = hypot(end.x - start.x, end.y - start.y)
            guard length > 1 else { return }
            let angle = atan2(end.y - start.y, end.x - start.x)
            let head = min(length * 0.5, max(width * 4.4, 14))
            let spread = head * 0.62
            let direction = CGPoint(x: cos(angle), y: sin(angle))
            let normal = CGPoint(x: -direction.y, y: direction.x)
            let base = CGPoint(x: end.x - direction.x * head * 0.82, y: end.y - direction.y * head * 0.82)
            let backCenter = CGPoint(x: end.x - direction.x * head, y: end.y - direction.y * head)
            let path = CGMutablePath()
            let tail = width * 0.25
            path.move(to: CGPoint(x: start.x + normal.x * tail, y: start.y + normal.y * tail))
            path.addLine(to: CGPoint(x: base.x + normal.x * width / 2, y: base.y + normal.y * width / 2))
            path.addLine(to: CGPoint(x: backCenter.x + normal.x * spread, y: backCenter.y + normal.y * spread))
            path.addLine(to: end)
            path.addLine(to: CGPoint(x: backCenter.x - normal.x * spread, y: backCenter.y - normal.y * spread))
            path.addLine(to: CGPoint(x: base.x - normal.x * width / 2, y: base.y - normal.y * width / 2))
            path.addLine(to: CGPoint(x: start.x - normal.x * tail, y: start.y - normal.y * tail))
            path.closeSubpath()
            shadow(context, width, displayScale)
            context.setFillColor(color)
            context.setStrokeColor(color)
            context.setLineJoin(.round)
            context.setLineWidth(width * 0.3)
            context.addPath(path)
            context.drawPath(using: .fillStroke)

        case .pen(let points):
            guard points.count > 1 else { return }
            let path = CGMutablePath()
            path.move(to: points[0])
            for index in 1..<points.count {
                let previous = points[index - 1], current = points[index]
                path.addQuadCurve(to: CGPoint(x: (previous.x + current.x) / 2, y: (previous.y + current.y) / 2), control: previous)
            }
            path.addLine(to: points[points.count - 1])
            shadow(context, width, displayScale)
            context.setStrokeColor(color)
            context.setLineWidth(width)
            context.setLineCap(.round)
            context.setLineJoin(.round)
            context.addPath(path)
            context.strokePath()

        case .step(let center, let number):
            let radius = stepRadius(width)
            let circle = CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2)
            shadow(context, width, displayScale)
            context.setFillColor(color)
            context.fillEllipse(in: circle)
            context.setShadow(offset: .zero, blur: 0, color: nil)
            context.setStrokeColor(NSColor.white.cgColor)
            context.setLineWidth(max(1.5, radius * 0.12))
            context.strokeEllipse(in: circle.insetBy(dx: radius * 0.06, dy: radius * 0.06))
            let textColor: NSColor = annotation.color.isLight ? .black : .white
            let label = NSAttributedString(string: "\(number)", attributes: [
                .font: NSFont.systemFont(ofSize: radius * 1.05, weight: .heavy),
                .foregroundColor: textColor,
            ])
            let size = label.size()
            label.draw(at: CGPoint(x: center.x - size.width / 2, y: center.y - size.height / 2))

        case .text(let origin, let string):
            let textColor = annotation.color
            let outline: NSColor = textColor.isLight ? NSColor.black.withAlphaComponent(0.75) : .white
            let font = NSFont.systemFont(ofSize: annotation.fontSize, weight: .bold)
            let outlined = NSAttributedString(string: string, attributes: [
                .font: font, .foregroundColor: outline, .strokeColor: outline, .strokeWidth: -16,
            ])
            let filled = NSAttributedString(string: string, attributes: [.font: font, .foregroundColor: textColor])
            context.setShadow(offset: CGSize(width: 0, height: -1), blur: 3 * displayScale, color: NSColor.black.withAlphaComponent(0.25).cgColor)
            outlined.draw(at: origin)
            context.setShadow(offset: .zero, blur: 0, color: nil)
            filled.draw(at: origin)
        }
    }
}

extension NSColor {
    var isLight: Bool {
        guard let rgb = usingColorSpace(.sRGB) else { return false }
        return rgb.redComponent * 0.299 + rgb.greenComponent * 0.587 + rgb.blueComponent * 0.114 > 0.72
    }
}

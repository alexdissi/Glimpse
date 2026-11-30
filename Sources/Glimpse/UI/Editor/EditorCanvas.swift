import AppKit
import GlimpseCore
import SwiftUI

struct EditorCanvasRepresentable: NSViewRepresentable {
    let document: EditorDocument

    func makeNSView(context: Context) -> EditorCanvasView {
        EditorCanvasView(document: document)
    }

    func updateNSView(_ view: EditorCanvasView, context: Context) {
        _ = document.revision
        _ = document.selectedID
        _ = document.tool
        view.refresh()
    }
}

final class EditorCanvasView: NSView {
    private let document: EditorDocument
    private let backdrop = NSView()
    private let overlay: AnnotationOverlay

    init(document: EditorDocument) {
        self.document = document
        overlay = AnnotationOverlay(document: document)
        super.init(frame: .zero)
        wantsLayer = true
        backdrop.wantsLayer = true
        backdrop.layer?.contents = document.image
        backdrop.layer?.contentsGravity = .resize
        backdrop.layer?.magnificationFilter = .linear
        backdrop.layer?.minificationFilter = .trilinear
        backdrop.layer?.shadowColor = NSColor.black.cgColor
        backdrop.layer?.shadowOpacity = 0.28
        backdrop.layer?.shadowRadius = 18
        backdrop.layer?.shadowOffset = CGSize(width: 0, height: -6)
        addSubview(backdrop)
        addSubview(overlay)
    }

    required init?(coder: NSCoder) { nil }

    override var isFlipped: Bool { true }

    override func layout() {
        super.layout()
        let rect = imageRect()
        backdrop.frame = rect
        overlay.frame = bounds
        overlay.imageRect = rect
        overlay.needsDisplay = true
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        window?.makeFirstResponder(overlay)
    }

    func refresh() {
        overlay.needsDisplay = true
        overlay.updateCursor()
    }

    private func imageRect() -> CGRect {
        let image = document.image
        let available = bounds.insetBy(dx: 36, dy: 36)
        guard available.width > 0, available.height > 0 else { return .zero }
        let backing = window?.backingScaleFactor ?? 2
        let fit = min(available.width / CGFloat(image.width), available.height / CGFloat(image.height))
        let scale = min(fit, 1 / backing * 1.5)
        let size = CGSize(width: CGFloat(image.width) * scale, height: CGFloat(image.height) * scale)
        return CGRect(x: bounds.midX - size.width / 2, y: bounds.midY - size.height / 2, width: size.width, height: size.height).integral
    }
}

final class AnnotationOverlay: NSView, NSTextFieldDelegate {
    private let document: EditorDocument
    var imageRect: CGRect = .zero

    private var draft: Annotation?
    private var dragOrigin: CGPoint?
    private var moving: Annotation?
    private var editingField: NSTextField?
    private var editingOrigin: CGPoint = .zero

    init(document: EditorDocument) {
        self.document = document
        super.init(frame: .zero)
    }

    required init?(coder: NSCoder) { nil }

    override var isFlipped: Bool { true }
    override var acceptsFirstResponder: Bool { true }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    private var scale: CGFloat { imageRect.width / CGFloat(max(document.image.width, 1)) }

    private func toImage(_ point: CGPoint) -> CGPoint {
        CGPoint(x: (point.x - imageRect.minX) / scale, y: (point.y - imageRect.minY) / scale)
    }

    private func toView(_ point: CGPoint) -> CGPoint {
        CGPoint(x: point.x * scale + imageRect.minX, y: point.y * scale + imageRect.minY)
    }

    func updateCursor() {
        window?.invalidateCursorRects(for: self)
    }

    override func resetCursorRects() {
        addCursorRect(imageRect, cursor: document.tool == .select ? .arrow : (document.tool == .text ? .iBeam : .crosshair))
    }

    override func draw(_ dirtyRect: NSRect) {
        guard let context = NSGraphicsContext.current?.cgContext, !imageRect.isEmpty else { return }
        context.saveGState()
        context.clip(to: imageRect)
        context.translateBy(x: imageRect.minX, y: imageRect.minY)
        context.scaleBy(x: scale, y: scale)
        var items = document.annotations
        if let moving, let index = items.firstIndex(where: { $0.id == moving.id }) { items[index] = moving }
        if let draft { items.append(draft) }
        AnnotationRenderer.draw(items, base: document.image, in: context, cache: document.pixelCache, displayScale: scale)
        context.restoreGState()

        if let selected = items.first(where: { $0.id == document.selectedID }) {
            let bounds = selected.bounds
            let rect = CGRect(origin: toView(bounds.origin), size: CGSize(width: bounds.width * scale, height: bounds.height * scale))
                .insetBy(dx: -4, dy: -4)
            let path = NSBezierPath(roundedRect: rect, xRadius: 5, yRadius: 5)
            path.lineWidth = 1.5
            path.setLineDash([5, 4], count: 2, phase: 0)
            NSColor.controlAccentColor.setStroke()
            path.stroke()
        }
    }

    override func mouseDown(with event: NSEvent) {
        window?.makeFirstResponder(self)
        commitTextField()
        let viewPoint = convert(event.locationInWindow, from: nil)
        let point = toImage(viewPoint)
        dragOrigin = point

        switch document.tool {
        case .select:
            if let hit = document.hitTest(point) {
                document.selectedID = hit.id
                moving = hit
            } else {
                document.selectedID = nil
            }
        case .step:
            document.add(document.make(.step(point, document.nextStep)))
        case .text:
            if imageRect.contains(viewPoint) { beginTextField(at: viewPoint) }
        case .pen:
            draft = document.make(.pen([point]))
        default:
            draft = nil
        }
        needsDisplay = true
    }

    override func mouseDragged(with event: NSEvent) {
        guard let origin = dragOrigin else { return }
        var point = toImage(convert(event.locationInWindow, from: nil))
        let shift = event.modifierFlags.contains(.shift)
        switch document.tool {
        case .select:
            guard var moving, let original = document.annotations.first(where: { $0.id == moving.id }) else { return }
            moving = original.moved(by: CGSize(width: point.x - origin.x, height: point.y - origin.y))
            self.moving = moving
        case .arrow:
            if shift { point = snapAngle(from: origin, to: point) }
            draft = document.make(.arrow(origin, point))
        case .rectangle:
            draft = document.make(.rectangle(rect(origin, point, square: shift)))
        case .pixelate:
            draft = document.make(.pixelate(rect(origin, point, square: shift)))
        case .highlight:
            let raw = rect(origin, point, square: false)
            let height = max(raw.height, document.baseFontSize * 0.9)
            draft = document.make(.highlight([CGRect(x: raw.minX, y: raw.midY - height / 2, width: raw.width, height: height)]))
        case .pen:
            if case .pen(var points) = draft?.kind {
                points.append(point)
                draft?.kind = .pen(points)
            }
        case .step, .text:
            break
        }
        needsDisplay = true
    }

    override func mouseUp(with event: NSEvent) {
        defer {
            dragOrigin = nil
            draft = nil
            moving = nil
            needsDisplay = true
        }
        if let moving, let original = document.annotations.first(where: { $0.id == moving.id }), moving != original {
            document.replace(moving)
            return
        }
        guard var draft else { return }
        switch draft.kind {
        case .arrow(let start, let end):
            guard hypot(end.x - start.x, end.y - start.y) > 6 else { return }
        case .rectangle(let rect), .pixelate(let rect):
            guard rect.width > 4, rect.height > 4 else { return }
        case .highlight(let rects):
            guard let raw = rects.first, raw.width > 4 else { return }
            draft.kind = .highlight(snap(raw))
        case .pen(let points):
            guard points.count > 2 else { return }
        default:
            break
        }
        document.add(draft)
    }

    private func snap(_ raw: CGRect) -> [CGRect] {
        let hits = document.pixelWords.filter { $0.intersects(raw) }
        guard !hits.isEmpty else { return [raw] }
        var lines: [CGRect] = []
        for word in hits.sorted(by: { $0.minY < $1.minY }) {
            if let index = lines.firstIndex(where: { abs($0.midY - word.midY) < word.height * 0.6 }) {
                lines[index] = lines[index].union(word)
            } else {
                lines.append(word)
            }
        }
        return lines.map { $0.insetBy(dx: -$0.height * 0.18, dy: -$0.height * 0.16) }
    }

    private func rect(_ a: CGPoint, _ b: CGPoint, square: Bool) -> CGRect {
        var end = b
        if square {
            let side = max(abs(b.x - a.x), abs(b.y - a.y))
            end = CGPoint(x: a.x + (b.x >= a.x ? side : -side), y: a.y + (b.y >= a.y ? side : -side))
        }
        return CGRect(x: min(a.x, end.x), y: min(a.y, end.y), width: abs(end.x - a.x), height: abs(end.y - a.y))
    }

    private func snapAngle(from origin: CGPoint, to point: CGPoint) -> CGPoint {
        let angle = atan2(point.y - origin.y, point.x - origin.x)
        let snapped = (angle / (.pi / 4)).rounded() * (.pi / 4)
        let length = hypot(point.x - origin.x, point.y - origin.y)
        return CGPoint(x: origin.x + cos(snapped) * length, y: origin.y + sin(snapped) * length)
    }

    override func keyDown(with event: NSEvent) {
        if event.modifierFlags.intersection([.command, .control, .option]).isEmpty {
            switch Int(event.keyCode) {
            case 51, 117:
                document.deleteSelected()
                needsDisplay = true
                return
            case 53:
                document.selectedID = nil
                needsDisplay = true
                return
            default:
                if let character = event.charactersIgnoringModifiers?.lowercased().first,
                   let tool = EditorTool.allCases.first(where: { $0.key == character }) {
                    document.tool = tool
                    return
                }
                if let digit = event.charactersIgnoringModifiers.flatMap(Int.init), (1...EditorDocument.palette.count).contains(digit) {
                    document.color = EditorDocument.palette[digit - 1]
                    return
                }
            }
        }
        super.keyDown(with: event)
    }

    private func beginTextField(at point: CGPoint) {
        let field = NSTextField(string: "")
        field.isBordered = false
        field.drawsBackground = false
        field.focusRingType = .none
        field.font = NSFont.systemFont(ofSize: document.baseFontSize * scale, weight: .bold)
        field.textColor = document.color
        field.placeholderString = "Type…"
        field.delegate = self
        field.cell?.wraps = false
        field.cell?.isScrollable = true
        field.frame = CGRect(x: point.x - 2, y: point.y, width: max(160, imageRect.maxX - point.x), height: document.baseFontSize * scale * 1.4)
        addSubview(field)
        window?.makeFirstResponder(field)
        editingField = field
        editingOrigin = toImage(point)
    }

    func controlTextDidEndEditing(_ notification: Notification) {
        commitTextField()
    }

    private func commitTextField() {
        guard let field = editingField else { return }
        editingField = nil
        let text = field.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        field.removeFromSuperview()
        if !text.isEmpty { document.add(document.make(.text(editingOrigin, text))) }
        window?.makeFirstResponder(self)
        needsDisplay = true
    }
}

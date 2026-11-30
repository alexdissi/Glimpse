import AppKit
import QuartzCore

enum SelectionMode {
    case area
    case window
    case scrollArea
}

struct SelectionResult {
    enum Kind {
        case area
        case window(WindowInfo)
        case scrollArea
    }

    var kind: Kind
    var image: CGImage
    var globalRect: CGRect
    var screen: NSScreen
}

@MainActor
final class SelectionSession {
    private(set) var mode: SelectionMode
    private let frozen: [FrozenScreen]
    private let windowInfos: [WindowInfo]
    private let completion: (SelectionResult?) -> Void
    private var overlays: [OverlayWindow] = []
    private var finished = false
    private var previousApp: NSRunningApplication?

    init(frozen: [FrozenScreen], windows: [WindowInfo], mode: SelectionMode, completion: @escaping (SelectionResult?) -> Void) {
        self.frozen = frozen
        self.windowInfos = windows
        self.mode = mode
        self.completion = completion
    }

    func begin() {
        previousApp = NSWorkspace.shared.frontmostApplication
        let mouse = NSEvent.mouseLocation
        for item in frozen {
            let window = OverlayWindow(screen: item.screen)
            let view = OverlayView(frozen: item, session: self)
            window.contentView = view
            window.orderFrontRegardless()
            overlays.append(window)
        }
        NSApp.activate()
        if let key = overlays.first(where: { $0.frame.contains(mouse) }) ?? overlays.first {
            key.makeKeyAndOrderFront(nil)
            key.makeFirstResponder(key.contentView)
        }
        NSCursor.crosshair.set()
        refreshAll()
    }

    func toggleMode() {
        guard mode != .scrollArea else { return }
        mode = mode == .area ? .window : .area
        refreshAll()
    }

    func refreshAll() {
        for overlay in overlays { (overlay.contentView as? OverlayView)?.prime() }
    }

    func window(at globalPoint: CGPoint) -> WindowInfo? {
        windowInfos.first { $0.frame.contains(globalPoint) }
    }

    func finish(_ result: SelectionResult?) {
        guard !finished else { return }
        finished = true
        for overlay in overlays { overlay.orderOut(nil) }
        overlays.removeAll()
        NSCursor.arrow.set()
        if let previousApp, previousApp.processIdentifier != ProcessInfo.processInfo.processIdentifier {
            previousApp.activate()
        }
        completion(result)
    }
}

final class OverlayWindow: NSWindow {
    init(screen: NSScreen) {
        super.init(contentRect: screen.frame, styleMask: [.borderless], backing: .buffered, defer: false)
        setFrame(screen.frame, display: false)
        level = .screenSaver
        isOpaque = true
        backgroundColor = .black
        hasShadow = false
        isReleasedWhenClosed = false
        acceptsMouseMovedEvents = true
        animationBehavior = .none
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
    }

    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }
}

final class OverlayView: NSView {
    private let frozen: FrozenScreen
    private weak var session: SelectionSession?

    private let imageLayer = CALayer()
    private let dimLayer = CAShapeLayer()
    private let borderLayer = CAShapeLayer()
    private let crosshairLayer = CAShapeLayer()
    private let labelBackground = CALayer()
    private let labelLayer = CATextLayer()
    private let loupeLayer = CALayer()
    private let loupeImage = CALayer()
    private let loupeGrid = CAShapeLayer()
    private let loupeCenter = CAShapeLayer()
    private let loupeCoordinates = CATextLayer()
    private let hintBackground = CALayer()
    private let hintLayer = CATextLayer()

    private var dragStart: CGPoint?
    private var selection: CGRect?
    private var mouse: CGPoint = .zero
    private var hovered: WindowInfo?
    private var trackingArea: NSTrackingArea?

    private let loupeSize: CGFloat = 132
    private let loupePixels = 15

    init(frozen: FrozenScreen, session: SelectionSession) {
        self.frozen = frozen
        self.session = session
        super.init(frame: CGRect(origin: .zero, size: frozen.screen.frame.size))
        layer = CALayer()
        wantsLayer = true
        buildLayers()
        let location = NSEvent.mouseLocation
        mouse = CGPoint(x: location.x - frozen.screen.frame.minX, y: location.y - frozen.screen.frame.minY)
    }

    required init?(coder: NSCoder) { nil }

    override var acceptsFirstResponder: Bool { true }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    private var scale: CGFloat { CGFloat(frozen.image.width) / max(bounds.width, 1) }

    private func buildLayers() {
        guard let root = layer else { return }
        let contentsScale = frozen.screen.backingScaleFactor

        imageLayer.contents = frozen.image
        imageLayer.frame = bounds
        imageLayer.contentsGravity = .resize
        root.addSublayer(imageLayer)

        dimLayer.fillRule = .evenOdd
        dimLayer.fillColor = NSColor.black.withAlphaComponent(0.42).cgColor
        root.addSublayer(dimLayer)

        borderLayer.fillColor = NSColor.clear.cgColor
        borderLayer.strokeColor = NSColor.white.cgColor
        borderLayer.lineWidth = 1
        root.addSublayer(borderLayer)

        crosshairLayer.strokeColor = NSColor.white.withAlphaComponent(0.55).cgColor
        crosshairLayer.lineWidth = 1
        crosshairLayer.lineDashPattern = [4, 4]
        root.addSublayer(crosshairLayer)

        labelBackground.backgroundColor = NSColor.black.withAlphaComponent(0.72).cgColor
        labelBackground.cornerRadius = 7
        labelBackground.cornerCurve = .continuous
        labelLayer.fontSize = 12
        labelLayer.font = NSFont.monospacedDigitSystemFont(ofSize: 12, weight: .semibold)
        labelLayer.foregroundColor = NSColor.white.cgColor
        labelLayer.alignmentMode = .center
        labelLayer.truncationMode = .end
        labelLayer.contentsScale = contentsScale
        labelBackground.addSublayer(labelLayer)
        root.addSublayer(labelBackground)

        loupeLayer.frame = CGRect(x: 0, y: 0, width: loupeSize, height: loupeSize + 22)
        loupeLayer.backgroundColor = NSColor.black.withAlphaComponent(0.8).cgColor
        loupeLayer.cornerRadius = 14
        loupeLayer.cornerCurve = .continuous
        loupeLayer.borderColor = NSColor.white.withAlphaComponent(0.85).cgColor
        loupeLayer.borderWidth = 1.5
        loupeLayer.masksToBounds = true
        loupeImage.frame = CGRect(x: 0, y: 22, width: loupeSize, height: loupeSize)
        loupeImage.magnificationFilter = .nearest
        loupeImage.contentsGravity = .resize
        loupeLayer.addSublayer(loupeImage)
        loupeGrid.frame = loupeImage.frame
        loupeGrid.strokeColor = NSColor.white.withAlphaComponent(0.08).cgColor
        loupeGrid.lineWidth = 1
        loupeGrid.path = gridPath()
        loupeLayer.addSublayer(loupeGrid)
        loupeCenter.frame = loupeImage.frame
        loupeCenter.fillColor = NSColor.clear.cgColor
        loupeCenter.strokeColor = NSColor.white.cgColor
        loupeCenter.lineWidth = 1.5
        let cell = loupeSize / CGFloat(loupePixels)
        let middle = CGFloat(loupePixels / 2)
        loupeCenter.path = CGPath(rect: CGRect(x: cell * middle, y: cell * middle, width: cell, height: cell), transform: nil)
        loupeLayer.addSublayer(loupeCenter)
        loupeCoordinates.frame = CGRect(x: 0, y: 4, width: loupeSize, height: 15)
        loupeCoordinates.fontSize = 10.5
        loupeCoordinates.font = NSFont.monospacedDigitSystemFont(ofSize: 10.5, weight: .medium)
        loupeCoordinates.foregroundColor = NSColor.white.withAlphaComponent(0.9).cgColor
        loupeCoordinates.alignmentMode = .center
        loupeCoordinates.contentsScale = contentsScale
        loupeLayer.addSublayer(loupeCoordinates)
        root.addSublayer(loupeLayer)

        hintBackground.backgroundColor = NSColor.black.withAlphaComponent(0.66).cgColor
        hintBackground.cornerRadius = 15
        hintBackground.cornerCurve = .continuous
        hintLayer.fontSize = 12.5
        hintLayer.font = NSFont.systemFont(ofSize: 12.5, weight: .medium)
        hintLayer.foregroundColor = NSColor.white.withAlphaComponent(0.92).cgColor
        hintLayer.alignmentMode = .center
        hintLayer.contentsScale = contentsScale
        hintBackground.addSublayer(hintLayer)
        root.addSublayer(hintBackground)
    }

    private func gridPath() -> CGPath {
        let path = CGMutablePath()
        let cell = loupeSize / CGFloat(loupePixels)
        for index in 1..<loupePixels {
            let offset = CGFloat(index) * cell
            path.move(to: CGPoint(x: offset, y: 0))
            path.addLine(to: CGPoint(x: offset, y: loupeSize))
            path.move(to: CGPoint(x: 0, y: offset))
            path.addLine(to: CGPoint(x: loupeSize, y: offset))
        }
        return path
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let trackingArea { removeTrackingArea(trackingArea) }
        let area = NSTrackingArea(
            rect: bounds, options: [.mouseMoved, .activeAlways, .inVisibleRect, .cursorUpdate, .mouseEnteredAndExited],
            owner: self, userInfo: nil
        )
        addTrackingArea(area)
        trackingArea = area
    }

    override func cursorUpdate(with event: NSEvent) {
        NSCursor.crosshair.set()
    }

    override func mouseEntered(with event: NSEvent) {
        window?.makeKey()
        window?.makeFirstResponder(self)
        NSCursor.crosshair.set()
    }

    override func mouseExited(with event: NSEvent) {
        mouse = CGPoint(x: -1000, y: -1000)
        hovered = nil
        refresh()
    }

    override func mouseMoved(with event: NSEvent) {
        mouse = convert(event.locationInWindow, from: nil)
        updateHover()
        refresh()
    }

    override func mouseDown(with event: NSEvent) {
        mouse = convert(event.locationInWindow, from: nil)
        dragStart = mouse
        selection = nil
        refresh()
    }

    override func mouseDragged(with event: NSEvent) {
        mouse = convert(event.locationInWindow, from: nil)
        guard let start = dragStart, session?.mode != .window else { return }
        var end = mouse
        if event.modifierFlags.contains(.shift) {
            let side = max(abs(end.x - start.x), abs(end.y - start.y))
            end = CGPoint(x: start.x + (end.x >= start.x ? side : -side), y: start.y + (end.y >= start.y ? side : -side))
        }
        selection = CGRect(
            x: min(start.x, end.x), y: min(start.y, end.y), width: abs(end.x - start.x), height: abs(end.y - start.y)
        ).intersection(bounds)
        refresh()
    }

    override func mouseUp(with event: NSEvent) {
        mouse = convert(event.locationInWindow, from: nil)
        dragStart = nil
        if let selection, selection.width >= 4, selection.height >= 4 {
            finishArea(selection)
            return
        }
        selection = nil
        if session?.mode == .scrollArea {
            refresh()
            return
        }
        updateHover()
        if let hovered { finishWindow(hovered) }
    }

    override func rightMouseDown(with event: NSEvent) {
        session?.finish(nil)
    }

    override func keyDown(with event: NSEvent) {
        switch Int(event.keyCode) {
        case 53:
            session?.finish(nil)
        case 49:
            session?.toggleMode()
            updateHover()
            refresh()
        case 36, 76:
            if let selection, selection.width >= 4 { finishArea(selection) }
        case 123, 124, 125, 126:
            nudge(event)
        default:
            super.keyDown(with: event)
        }
    }

    private func nudge(_ event: NSEvent) {
        let step: CGFloat = event.modifierFlags.contains(.shift) ? 10 : 1
        var delta = CGPoint.zero
        switch Int(event.keyCode) {
        case 123: delta.x = -step
        case 124: delta.x = step
        case 125: delta.y = -step
        default: delta.y = step
        }
        if var selection {
            if event.modifierFlags.contains(.option) {
                selection.size.width = max(4, selection.width + delta.x)
                selection.size.height = max(4, selection.height + delta.y)
            } else {
                selection = selection.offsetBy(dx: delta.x, dy: delta.y)
            }
            self.selection = selection.intersection(bounds)
        } else {
            mouse = CGPoint(x: mouse.x + delta.x, y: mouse.y + delta.y)
            let global = CGPoint(x: mouse.x + frozen.screen.frame.minX, y: mouse.y + frozen.screen.frame.minY)
            let primaryHeight = NSScreen.screens.first?.frame.height ?? 0
            CGWarpMouseCursorPosition(CGPoint(x: global.x, y: primaryHeight - global.y))
        }
        refresh()
    }

    private func updateHover() {
        guard session?.mode == .window || (session?.mode == .area && dragStart == nil) else {
            hovered = nil
            return
        }
        let global = CGPoint(x: mouse.x + frozen.screen.frame.minX, y: mouse.y + frozen.screen.frame.minY)
        hovered = session?.window(at: global)
    }

    private func localRect(_ global: CGRect) -> CGRect {
        global.offsetBy(dx: -frozen.screen.frame.minX, dy: -frozen.screen.frame.minY)
    }

    private func pixelRect(_ rect: CGRect) -> CGRect {
        CGRect(
            x: rect.minX * scale, y: (bounds.height - rect.maxY) * scale,
            width: rect.width * scale, height: rect.height * scale
        ).integral
    }

    private func finishArea(_ rect: CGRect) {
        guard let image = frozen.image.cropping(to: pixelRect(rect)) else {
            session?.finish(nil)
            return
        }
        let global = rect.offsetBy(dx: frozen.screen.frame.minX, dy: frozen.screen.frame.minY)
        let kind: SelectionResult.Kind = session?.mode == .scrollArea ? .scrollArea : .area
        session?.finish(SelectionResult(kind: kind, image: image, globalRect: global, screen: frozen.screen))
    }

    private func finishWindow(_ info: WindowInfo) {
        let local = localRect(info.frame).intersection(bounds)
        guard !local.isEmpty, let image = frozen.image.cropping(to: pixelRect(local)) else { return }
        session?.finish(SelectionResult(kind: .window(info), image: image, globalRect: info.frame, screen: frozen.screen))
    }

    func prime() {
        updateHover()
        refresh()
    }

    func refresh() {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        defer { CATransaction.commit() }

        let mode = session?.mode ?? .area
        let inside = bounds.contains(mouse)
        let highlight: CGRect? = {
            if let selection { return selection }
            if dragStart == nil, let hovered, mode != .scrollArea { return localRect(hovered.frame).intersection(bounds) }
            return nil
        }()

        let dim = CGMutablePath()
        dim.addRect(bounds)
        let windowStyle = selection == nil && highlight != nil
        if let highlight, !highlight.isEmpty {
            if windowStyle {
                let radius: CGFloat = 12
                dim.addPath(CGPath(roundedRect: highlight, cornerWidth: radius, cornerHeight: radius, transform: nil))
                borderLayer.path = CGPath(roundedRect: highlight.insetBy(dx: -1.5, dy: -1.5), cornerWidth: radius + 1.5, cornerHeight: radius + 1.5, transform: nil)
            } else {
                dim.addRect(highlight)
                borderLayer.path = CGPath(rect: highlight.insetBy(dx: -0.5, dy: -0.5), transform: nil)
            }
        } else {
            borderLayer.path = nil
        }
        dimLayer.path = dim

        borderLayer.strokeColor = windowStyle ? NSColor.white.withAlphaComponent(0.95).cgColor : NSColor.white.cgColor
        borderLayer.lineWidth = windowStyle ? 3 : 1
        borderLayer.fillColor = NSColor.clear.cgColor
        dimLayer.fillColor = NSColor.black.withAlphaComponent(highlight != nil ? 0.45 : 0.2).cgColor

        let showCrosshair = inside && selection == nil && mode != .window && hovered == nil
        if showCrosshair {
            let path = CGMutablePath()
            path.move(to: CGPoint(x: mouse.x.rounded() + 0.5, y: 0))
            path.addLine(to: CGPoint(x: mouse.x.rounded() + 0.5, y: bounds.height))
            path.move(to: CGPoint(x: 0, y: mouse.y.rounded() + 0.5))
            path.addLine(to: CGPoint(x: bounds.width, y: mouse.y.rounded() + 0.5))
            crosshairLayer.path = path
        } else {
            crosshairLayer.path = nil
        }

        updateLabel(highlight: highlight, inside: inside)
        updateLoupe(visible: inside && mode != .window && (hovered == nil || dragStart != nil))
        updateHint(mode: mode)
    }

    private func updateLabel(highlight: CGRect?, inside: Bool) {
        let text: String
        let anchor: CGPoint
        if let selection {
            text = "\(Int((selection.width * scale).rounded())) × \(Int((selection.height * scale).rounded()))"
            anchor = CGPoint(x: selection.maxX, y: selection.minY)
        } else if let highlight, let hovered {
            text = "Click to capture  ·  " + (hovered.title.map { "\(hovered.app) — \($0)" } ?? hovered.app)
            anchor = CGPoint(x: highlight.midX, y: highlight.midY)
        } else {
            labelBackground.isHidden = true
            return
        }
        labelBackground.isHidden = !inside && selection == nil
        let font = NSFont.monospacedDigitSystemFont(ofSize: 12, weight: .semibold)
        let width = min((text as NSString).size(withAttributes: [.font: font]).width + 18, 420)
        labelLayer.string = text
        var frame = CGRect(x: anchor.x - width, y: anchor.y - 30, width: width, height: 22)
        if selection == nil { frame.origin = CGPoint(x: anchor.x - width / 2, y: anchor.y - 11) }
        frame.origin.x = min(max(8, frame.origin.x), bounds.width - width - 8)
        frame.origin.y = min(max(8, frame.origin.y), bounds.height - 30)
        labelBackground.frame = frame
        labelLayer.frame = CGRect(x: 6, y: 3, width: width - 12, height: 16)
    }

    private func updateLoupe(visible: Bool) {
        loupeLayer.isHidden = !visible
        guard visible else { return }
        let center = CGPoint(x: mouse.x * scale, y: (bounds.height - mouse.y) * scale)
        let half = CGFloat(loupePixels / 2)
        let sample = CGRect(
            x: center.x.rounded(.down) - half, y: center.y.rounded(.down) - half,
            width: CGFloat(loupePixels), height: CGFloat(loupePixels)
        )
        loupeImage.contents = frozen.image.cropping(to: sample)
        loupeCoordinates.string = "\(Int(center.x)), \(Int(center.y))"
        var origin = CGPoint(x: mouse.x + 22, y: mouse.y - loupeLayer.bounds.height - 22)
        if origin.x + loupeLayer.bounds.width > bounds.width - 8 { origin.x = mouse.x - loupeLayer.bounds.width - 22 }
        if origin.y < 8 { origin.y = mouse.y + 22 }
        loupeLayer.frame.origin = origin
    }

    private func updateHint(mode: SelectionMode) {
        let text: String = switch mode {
        case .area: "Drag to capture  ·  Click a window  ·  Space: window mode  ·  Esc to cancel"
        case .window: "Click a window to capture it  ·  Space: area mode  ·  Esc to cancel"
        case .scrollArea: "Select the part that scrolls  ·  Esc to cancel"
        }
        let font = NSFont.systemFont(ofSize: 12.5, weight: .medium)
        let width = (text as NSString).size(withAttributes: [.font: font]).width + 32
        hintLayer.string = text
        let frame = CGRect(x: (bounds.width - width) / 2, y: bounds.height - 76, width: width, height: 30)
        hintBackground.frame = frame
        hintLayer.frame = CGRect(x: 0, y: 7, width: width, height: 17)
        let nearMouse = frame.insetBy(dx: -40, dy: -40).contains(mouse)
        hintBackground.opacity = selection != nil || nearMouse ? 0 : 1
    }
}

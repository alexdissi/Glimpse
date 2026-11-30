import AppKit
import GlimpseCore
import SwiftUI

@MainActor
@Observable
final class ScrollCaptureState {
    var height = 0
    var full = false
}

@MainActor
final class ScrollCaptureSession {
    let state = ScrollCaptureState()
    private let rect: CGRect
    private let screen: NSScreen
    private let completion: (CGImage?) -> Void
    private let stitcher = ScrollStitcher()
    private let queue = DispatchQueue(label: "glimpse.scroll-stitch", qos: .userInitiated)
    private var loop: Task<Void, Never>?
    private var border: NSPanel?
    private var hud: HUDPanel?
    private var finished = false

    init(rect: CGRect, screen: NSScreen, completion: @escaping (CGImage?) -> Void) {
        self.rect = rect
        self.screen = screen
        self.completion = completion
    }

    func start() {
        showBorder()
        showHUD()
        loop = Task { [weak self] in
            guard let self else { return }
            guard let grab = try? await ScreenCapturer.regionCapturer(screen: self.screen, rect: self.rect) else {
                self.cancel()
                return
            }
            while !Task.isCancelled {
                if let frame = await grab() { await self.feed(frame) }
                if self.state.full { break }
                try? await Task.sleep(for: .milliseconds(70))
            }
        }
    }

    private func feed(_ frame: CGImage) async {
        let stitcher = self.stitcher
        let result: (Int, Bool) = await withCheckedContinuation { continuation in
            queue.async {
                stitcher.add(frame)
                continuation.resume(returning: (stitcher.totalHeight, stitcher.isFull))
            }
        }
        state.height = result.0
        state.full = result.1
    }

    func done() {
        guard !finished else { return }
        finished = true
        loop?.cancel()
        let stitcher = self.stitcher
        queue.async {
            let image = stitcher.render()
            DispatchQueue.main.async {
                self.close()
                self.completion(image)
            }
        }
    }

    func cancel() {
        guard !finished else { return }
        finished = true
        loop?.cancel()
        close()
        completion(nil)
    }

    private func close() {
        border?.orderOut(nil)
        hud?.fadeOut()
        border = nil
    }

    private func showBorder() {
        let frame = rect.insetBy(dx: -3, dy: -3)
        let panel = NSPanel(contentRect: frame, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.level = .statusBar
        panel.backgroundColor = .clear
        panel.isOpaque = false
        panel.hasShadow = false
        panel.ignoresMouseEvents = true
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]
        let view = NSView(frame: CGRect(origin: .zero, size: frame.size))
        view.wantsLayer = true
        let shape = CAShapeLayer()
        shape.path = CGPath(roundedRect: view.bounds.insetBy(dx: 1.5, dy: 1.5), cornerWidth: 4, cornerHeight: 4, transform: nil)
        shape.fillColor = NSColor.clear.cgColor
        shape.strokeColor = NSColor.controlAccentColor.cgColor
        shape.lineWidth = 2
        shape.lineDashPattern = [7, 5]
        let dash = CABasicAnimation(keyPath: "lineDashPhase")
        dash.fromValue = 0
        dash.toValue = 12
        dash.duration = 0.6
        dash.repeatCount = .infinity
        shape.add(dash, forKey: "march")
        view.layer?.addSublayer(shape)
        panel.contentView = view
        panel.orderFrontRegardless()
        border = panel
    }

    private func showHUD() {
        let view = ScrollHUD(state: state, done: { [weak self] in self?.done() }, cancel: { [weak self] in self?.cancel() })
        let panel = HUDPanel(rootView: view)
        let size = panel.frame.size
        var origin = CGPoint(x: rect.midX - size.width / 2, y: rect.minY - size.height - 6)
        let visible = screen.visibleFrame
        if origin.y < visible.minY { origin.y = rect.maxY + 6 }
        if origin.y + size.height > visible.maxY { origin.y = rect.minY + 12 }
        origin.x = min(max(visible.minX + 8, origin.x), visible.maxX - size.width - 8)
        panel.setFrameOrigin(origin)
        panel.fadeIn()
        hud = panel
    }
}

struct ScrollHUD: View {
    let state: ScrollCaptureState
    let done: () -> Void
    let cancel: () -> Void

    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: "arrow.down.to.line.compact")
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(.tint)
                .symbolEffect(.bounce, options: .repeating, isActive: state.height == 0)
            VStack(alignment: .leading, spacing: 1) {
                Text(state.full ? "Maximum length reached" : "Scroll slowly through the content")
                    .font(.system(size: 13, weight: .semibold))
                Text("\(state.height.formatted()) px captured")
                    .font(.system(size: 11.5).monospacedDigit())
                    .foregroundStyle(.secondary)
                    .contentTransition(.numericText())
            }
            .frame(minWidth: 210, alignment: .leading)
            Button("Cancel", action: cancel)
                .buttonStyle(.glass)
            Button("Done", action: done)
                .buttonStyle(.glassProminent)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 11)
        .glassEffect(.regular, in: Capsule())
        .padding(12)
        .animation(.snappy, value: state.height)
    }
}

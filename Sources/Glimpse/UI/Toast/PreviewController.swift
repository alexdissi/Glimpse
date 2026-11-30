import AppKit
import GlimpseCore
import SwiftUI

@MainActor
@Observable
final class PreviewState {
    var image: NSImage?
    var aspect: CGFloat = 0.6
    var shot: Shot?
    var naming = true
    var refining = false
    var hovering = false
}

@MainActor
final class PreviewController {
    let state = PreviewState()
    private var panel: HUDPanel?
    private var dismissTask: Task<Void, Never>?

    var onCopy: (Shot) -> Void = { _ in }
    var onEdit: (Shot) -> Void = { _ in }
    var onBeautify: (Shot) -> Void = { _ in }
    var onOpen: (Shot) -> Void = { _ in }

    func show(image: CGImage) {
        let preview = ImageFile.scaled(image, maxDimension: 640)
        state.image = NSImage(cgImage: preview, size: NSSize(width: preview.width, height: preview.height))
        state.aspect = CGFloat(image.height) / CGFloat(max(image.width, 1))
        state.shot = nil
        state.naming = true
        state.refining = false

        let panel = self.panel ?? makePanel()
        self.panel = panel
        panel.alphaValue = 1
        panel.orderOut(nil)
        panel.setContentSize(panel.contentView?.fittingSize ?? .zero)
        let visible = ScreenCapturer.screenUnderMouse.visibleFrame
        let size = panel.frame.size
        panel.setFrameOrigin(CGPoint(x: visible.maxX - size.width - 8, y: visible.minY + 8))
        panel.fadeIn(slide: 40)
        scheduleDismiss(after: 7)
    }

    func update(_ shot: Shot, refining: Bool = false) {
        withAnimation(.snappy(duration: 0.25)) {
            state.shot = shot
            state.naming = false
            state.refining = refining
        }
    }

    func dismiss() {
        dismissTask?.cancel()
        panel?.fadeOut()
    }

    private func scheduleDismiss(after seconds: Double) {
        dismissTask?.cancel()
        dismissTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(seconds))
            guard let self, !Task.isCancelled else { return }
            if self.state.hovering {
                self.scheduleDismiss(after: 2.5)
            } else {
                self.panel?.fadeOut()
            }
        }
    }

    private func makePanel() -> HUDPanel {
        let card = PreviewCard(
            state: state,
            copy: { [weak self] in self?.perform(self?.onCopy) },
            edit: { [weak self] in self?.perform(self?.onEdit) },
            beautify: { [weak self] in self?.perform(self?.onBeautify) },
            open: { [weak self] in self?.perform(self?.onOpen) },
            close: { [weak self] in self?.dismiss() }
        )
        return HUDPanel(rootView: card)
    }

    private func perform(_ action: ((Shot) -> Void)?) {
        guard let shot = state.shot, let action else { return }
        action(shot)
        dismiss()
    }
}

struct PreviewCard: View {
    @Bindable var state: PreviewState
    let copy: () -> Void
    let edit: () -> Void
    let beautify: () -> Void
    let open: () -> Void
    let close: () -> Void

    private let width: CGFloat = 264

    private var imageHeight: CGFloat {
        min(max(width * state.aspect, 96), 210)
    }

    var body: some View {
        VStack(spacing: 0) {
            ZStack {
                if let image = state.image {
                    Image(nsImage: image)
                        .resizable()
                        .interpolation(.high)
                        .aspectRatio(contentMode: .fill)
                        .frame(width: width, height: imageHeight)
                        .clipped()
                }
                if state.hovering {
                    Color.black.opacity(0.28)
                    HStack(spacing: 10) {
                        GlassIconButton(symbol: "doc.on.doc", help: "Copy", size: 34, action: copy)
                        GlassIconButton(symbol: "pencil.tip.crop.circle", help: "Mark up", size: 34, action: edit)
                        GlassIconButton(symbol: "wand.and.stars", help: "Beautify", size: 34, action: beautify)
                        GlassIconButton(symbol: "rectangle.grid.2x2", help: "Show in library", size: 34, action: open)
                    }
                    .disabled(state.shot == nil)
                    .transition(.opacity.combined(with: .scale(scale: 0.94)))
                }
            }
            .frame(width: width, height: imageHeight)
            .clipShape(RoundedRectangle(cornerRadius: 13, style: .continuous))
            .overlay(alignment: .topTrailing) {
                if state.hovering {
                    GlassIconButton(symbol: "xmark", help: "Close", size: 22, action: close)
                        .padding(7)
                        .transition(.opacity)
                }
            }
            .onDrag {
                guard let url = state.shot?.url else { return NSItemProvider() }
                return NSItemProvider(contentsOf: url) ?? NSItemProvider()
            }

            HStack(spacing: 7) {
                if state.naming {
                    ProgressView().controlSize(.mini)
                    Text("Reading and naming…")
                        .foregroundStyle(.secondary)
                } else if let shot = state.shot {
                    Image(systemName: state.refining ? "sparkle" : "checkmark.circle.fill")
                        .foregroundStyle(.tint)
                        .symbolEffect(.pulse, isActive: state.refining)
                    Text(shot.fileName)
                        .lineLimit(1)
                        .truncationMode(.middle)
                        .contentTransition(.interpolate)
                    Spacer(minLength: 0)
                    if shot.sensitiveCount > 0 {
                        Image(systemName: "eye.slash")
                            .foregroundStyle(.secondary)
                            .help("\(shot.sensitiveCount) private items are hidden when you copy")
                    }
                }
            }
            .font(.system(size: 12, weight: .medium))
            .frame(width: width - 8, height: 18, alignment: .leading)
            .padding(.top, 9)
            .padding(.bottom, 3)
        }
        .padding(7)
        .glassEffect(.regular, in: RoundedRectangle(cornerRadius: 19, style: .continuous))
        .onHover { hovering in
            withAnimation(.easeOut(duration: 0.16)) { state.hovering = hovering }
        }
        .padding(14)
    }
}

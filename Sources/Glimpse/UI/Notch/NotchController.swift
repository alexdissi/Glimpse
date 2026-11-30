import AppKit
import GlimpseCore
import SwiftUI

enum NotchMode: Equatable {
    case closed, menu, busy, result
}

@MainActor
@Observable
final class NotchState {
    var mode: NotchMode = .closed
    var notchSize = CGSize(width: 185, height: 32)
    var image: NSImage?
    var shot: Shot?
    var naming = true
    var hovering = false

    var bodySize: CGSize {
        switch mode {
        case .closed: notchSize
        case .menu: CGSize(width: 540, height: notchSize.height + 156)
        case .busy: CGSize(width: notchSize.width + 76, height: notchSize.height)
        case .result: CGSize(width: 440, height: notchSize.height + 84)
        }
    }

    var ear: CGFloat { mode == .closed ? 0 : 9 }

    var bottomRadius: CGFloat {
        switch mode {
        case .closed, .busy: 10
        case .menu: 28
        case .result: 24
        }
    }
}

@MainActor
final class NotchController {
    let state = NotchState()
    private var panel: NotchPanel?
    private var screen: NSScreen?
    private var monitors: [Any] = []
    private var screenObserver: NSObjectProtocol?
    private var closeTask: Task<Void, Never>?
    private var openTask: Task<Void, Never>?
    private var resultTask: Task<Void, Never>?

    var onCapture: (NotchAction) -> Void = { _ in }
    var onCopy: (Shot) -> Void = { _ in }
    var onEdit: (Shot) -> Void = { _ in }
    var onBeautify: (Shot) -> Void = { _ in }
    var onOpen: (Shot?) -> Void = { _ in }

    private static let panelSize = CGSize(width: 700, height: 300)

    static var notchScreen: NSScreen? {
        NSScreen.screens.first { $0.safeAreaInsets.top > 0 && $0.auxiliaryTopLeftArea != nil }
    }

    var isActive: Bool { panel != nil }

    func handles(screen candidate: NSScreen) -> Bool {
        guard let screen, isActive else { return false }
        return ScreenCapturer.displayID(of: screen) == ScreenCapturer.displayID(of: candidate)
    }

    func enable(_ enabled: Bool) {
        teardown()
        guard enabled, let screen = Self.notchScreen,
              let left = screen.auxiliaryTopLeftArea, let right = screen.auxiliaryTopRightArea
        else { return }
        self.screen = screen
        let notchWidth = screen.frame.width - left.width - right.width
        state.notchSize = CGSize(width: notchWidth, height: screen.safeAreaInsets.top)
        state.mode = .closed

        let panel = NotchPanel(rootView: NotchView(state: state, controller: self).environment(AppModel.shared).tint(.brand))
        let notchMidX = screen.frame.minX + left.width + notchWidth / 2
        panel.setFrame(
            CGRect(x: notchMidX - Self.panelSize.width / 2, y: screen.frame.maxY - Self.panelSize.height, width: Self.panelSize.width, height: Self.panelSize.height),
            display: false
        )
        panel.ignoresMouseEvents = true
        panel.orderFrontRegardless()
        self.panel = panel

        let handler: (NSEvent) -> Void = { [weak self] _ in
            MainActor.assumeIsolated { self?.mouseMoved() }
        }
        if let global = NSEvent.addGlobalMonitorForEvents(matching: [.mouseMoved, .leftMouseDragged], handler: handler) {
            monitors.append(global)
        }
        if let local = NSEvent.addLocalMonitorForEvents(matching: [.mouseMoved, .leftMouseDragged], handler: { event in
            handler(event)
            return event
        }) {
            monitors.append(local)
        }
        screenObserver = NotificationCenter.default.addObserver(forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self, self.isActive else { return }
                self.enable(true)
            }
        }
    }

    private func teardown() {
        monitors.forEach(NSEvent.removeMonitor)
        monitors = []
        if let screenObserver { NotificationCenter.default.removeObserver(screenObserver) }
        screenObserver = nil
        panel?.orderOut(nil)
        panel = nil
        screen = nil
    }

    private var shapeRect: CGRect {
        guard let screen, let panel else { return .zero }
        let size = state.bodySize
        let width = size.width + state.ear * 2
        return CGRect(x: panel.frame.midX - width / 2, y: screen.frame.maxY - size.height, width: width, height: size.height)
    }

    private func mouseMoved() {
        let location = NSEvent.mouseLocation
        switch state.mode {
        case .closed:
            let trigger = shapeRect.insetBy(dx: -6, dy: -2)
            if trigger.contains(location) {
                guard openTask == nil else { return }
                openTask = Task { [weak self] in
                    try? await Task.sleep(for: .milliseconds(70))
                    guard let self, !Task.isCancelled else { return }
                    self.openTask = nil
                    if self.shapeRect.insetBy(dx: -6, dy: -2).contains(NSEvent.mouseLocation) { self.openMenu() }
                }
            } else {
                openTask?.cancel()
                openTask = nil
            }
        case .menu, .result:
            let inside = shapeRect.insetBy(dx: -12, dy: -12).contains(location)
            state.hovering = inside
            if inside {
                closeTask?.cancel()
                closeTask = nil
            } else if state.mode == .menu, closeTask == nil {
                closeTask = Task { [weak self] in
                    try? await Task.sleep(for: .milliseconds(220))
                    guard let self, !Task.isCancelled else { return }
                    self.closeTask = nil
                    self.close()
                }
            }
        case .busy:
            break
        }
    }

    func openMenu() {
        guard state.mode == .closed else { return }
        NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
        set(.menu, animation: .spring(response: 0.42, dampingFraction: 0.74))
    }

    func close() {
        closeTask?.cancel()
        closeTask = nil
        resultTask?.cancel()
        set(.closed, animation: .spring(response: 0.36, dampingFraction: 0.9))
    }

    func perform(_ action: NotchAction) {
        close()
        onCapture(action)
    }

    func show(image: CGImage) {
        guard isActive else { return }
        let preview = ImageFile.scaled(image, maxDimension: 480)
        state.image = NSImage(cgImage: preview, size: NSSize(width: preview.width, height: preview.height))
        state.shot = nil
        state.naming = true
        set(.busy, animation: .spring(response: 0.38, dampingFraction: 0.8))
        resultTask?.cancel()
        resultTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(2.5))
            guard let self, !Task.isCancelled, self.state.mode == .busy else { return }
            self.revealResult()
        }
    }

    func update(_ shot: Shot) {
        guard isActive, state.mode == .busy || state.mode == .result else { return }
        withAnimation(.smooth(duration: 0.3)) {
            state.shot = shot
            state.naming = false
        }
        if state.mode == .busy { revealResult() }
    }

    func dismiss() {
        guard isActive, state.mode != .menu else { return }
        close()
    }

    private func revealResult() {
        set(.result, animation: .spring(response: 0.46, dampingFraction: 0.76))
        scheduleResultClose(after: 4.5)
    }

    private func scheduleResultClose(after seconds: Double) {
        resultTask?.cancel()
        resultTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(seconds))
            guard let self, !Task.isCancelled, self.state.mode == .result else { return }
            if self.state.hovering {
                self.scheduleResultClose(after: 1.5)
            } else {
                self.close()
            }
        }
    }

    func act(_ action: (Shot) -> Void) {
        guard let shot = state.shot else { return }
        close()
        action(shot)
    }

    private func set(_ mode: NotchMode, animation: Animation) {
        guard state.mode != mode else { return }
        if mode != .closed { panel?.ignoresMouseEvents = false }
        withAnimation(animation) { state.mode = mode }
        if mode == .closed {
            state.hovering = false
            Task { [weak self] in
                try? await Task.sleep(for: .milliseconds(380))
                guard let self, self.state.mode == .closed else { return }
                self.panel?.ignoresMouseEvents = true
            }
        }
    }
}

enum NotchAction: CaseIterable, Identifiable {
    case area, window, screen, scrolling, timer

    var id: Self { self }

    var title: String {
        switch self {
        case .area: "Area"
        case .window: "Window"
        case .screen: "Screen"
        case .scrolling: "Scrolling"
        case .timer: "Timer"
        }
    }

    var symbol: String {
        switch self {
        case .area: "rectangle.dashed"
        case .window: "macwindow"
        case .screen: "display"
        case .scrolling: "arrow.up.and.down.text.horizontal"
        case .timer: "timer"
        }
    }
}

final class NotchPanel: NSPanel {
    init<Content: View>(rootView: Content) {
        super.init(contentRect: .zero, styleMask: [.nonactivatingPanel, .borderless, .fullSizeContentView], backing: .buffered, defer: false)
        isFloatingPanel = true
        level = NSWindow.Level(rawValue: NSWindow.Level.mainMenu.rawValue + 3)
        backgroundColor = .clear
        isOpaque = false
        hasShadow = false
        hidesOnDeactivate = false
        isReleasedWhenClosed = false
        isMovable = false
        acceptsMouseMovedEvents = true
        animationBehavior = .none
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        let host = NSHostingView(rootView: rootView)
        host.sizingOptions = []
        contentView = host
    }

    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}

struct NotchShape: Shape {
    var ear: CGFloat
    var bottomRadius: CGFloat

    var animatableData: AnimatablePair<CGFloat, CGFloat> {
        get { AnimatablePair(ear, bottomRadius) }
        set {
            ear = newValue.first
            bottomRadius = newValue.second
        }
    }

    func path(in rect: CGRect) -> Path {
        let t = ear
        let b = min(bottomRadius, (rect.height) / 2, (rect.width - t * 2) / 2)
        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: rect.minY))
        path.addQuadCurve(to: CGPoint(x: rect.minX + t, y: rect.minY + t), control: CGPoint(x: rect.minX + t, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.minX + t, y: rect.maxY - b))
        path.addQuadCurve(to: CGPoint(x: rect.minX + t + b, y: rect.maxY), control: CGPoint(x: rect.minX + t, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.maxX - t - b, y: rect.maxY))
        path.addQuadCurve(to: CGPoint(x: rect.maxX - t, y: rect.maxY - b), control: CGPoint(x: rect.maxX - t, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.maxX - t, y: rect.minY + t))
        path.addQuadCurve(to: CGPoint(x: rect.maxX, y: rect.minY), control: CGPoint(x: rect.maxX - t, y: rect.minY))
        path.closeSubpath()
        return path
    }
}

private struct BlurIn: ViewModifier {
    let amount: Double

    func body(content: Content) -> some View {
        content
            .opacity(1 - amount)
            .blur(radius: amount * 6)
            .scaleEffect(1 - amount * 0.06, anchor: .top)
    }
}

private extension AnyTransition {
    static var notchContent: AnyTransition {
        .asymmetric(
            insertion: .modifier(active: BlurIn(amount: 1), identity: BlurIn(amount: 0))
                .animation(.smooth(duration: 0.32).delay(0.09)),
            removal: .modifier(active: BlurIn(amount: 1), identity: BlurIn(amount: 0))
                .animation(.easeIn(duration: 0.12))
        )
    }
}

struct NotchView: View {
    @Bindable var state: NotchState
    let controller: NotchController

    var body: some View {
        let size = state.bodySize
        let shape = NotchShape(ear: state.ear, bottomRadius: state.bottomRadius)
        ZStack(alignment: .top) {
            Color.black
            Group {
                switch state.mode {
                case .menu:
                    NotchMenu(controller: controller, notchHeight: state.notchSize.height)
                        .transition(.notchContent)
                case .busy:
                    NotchBusy(notchSize: state.notchSize)
                        .transition(.notchContent)
                case .result:
                    NotchResult(state: state, controller: controller)
                        .transition(.notchContent)
                case .closed:
                    EmptyView()
                }
            }
            .frame(width: size.width, height: size.height, alignment: .top)
        }
        .frame(width: size.width + state.ear * 2, height: size.height)
        .clipShape(shape)
        .background(
            shape
                .fill(.black)
                .shadow(color: .black.opacity(state.mode == .menu || state.mode == .result ? 0.35 : 0), radius: 18, y: 8)
        )
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .environment(\.colorScheme, .dark)
    }
}

private struct NotchMenu: View {
    @Environment(AppModel.self) private var app
    let controller: NotchController
    let notchHeight: CGFloat

    var body: some View {
        VStack(spacing: 12) {
            HStack(spacing: 6) {
                ForEach(NotchAction.allCases) { action in
                    NotchActionButton(action: action) { controller.perform(action) }
                }
            }
            HStack(spacing: 8) {
                if !app.recent.isEmpty {
                    Text("Recent")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(.white.opacity(0.45))
                    ForEach(app.recent.prefix(3)) { shot in
                        Button {
                            controller.close()
                            controller.onOpen(shot)
                        } label: {
                            ThumbnailView(url: shot.url, maxPixel: 200, contentMode: .fill)
                                .frame(width: 58, height: 36)
                                .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                                .overlay(RoundedRectangle(cornerRadius: 6, style: .continuous).strokeBorder(.white.opacity(0.12), lineWidth: 0.5))
                        }
                        .buttonStyle(.plain)
                        .onDrag { NSItemProvider(contentsOf: shot.url) ?? NSItemProvider() }
                        .help(shot.fileName)
                    }
                }
                Button {
                    controller.close()
                    controller.onOpen(nil)
                } label: {
                    HStack(spacing: 7) {
                        Image(systemName: "magnifyingglass")
                        Text("Search screenshots").lineLimit(1)
                        Spacer(minLength: 0)
                        Text(Shortcut.library.label).foregroundStyle(.white.opacity(0.3))
                    }
                    .font(.system(size: 12))
                    .foregroundStyle(.white.opacity(0.5))
                    .padding(.horizontal, 10)
                    .frame(height: 32)
                    .background(.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                    .contentShape(Rectangle())
                }
                .buttonStyle(NotchPressStyle())
            }
        }
        .padding(.top, notchHeight + 8)
        .padding(.horizontal, 16)
    }
}

private struct NotchActionButton: View {
    let action: NotchAction
    let perform: () -> Void
    @State private var hovering = false

    private var shortcut: String {
        switch action {
        case .area: Shortcut.area.label
        case .window: Shortcut.window.label
        case .screen: Shortcut.screen.label
        case .scrolling: Shortcut.scroll.label
        case .timer: "\(Preferences.shared.selfTimerSeconds) s"
        }
    }

    var body: some View {
        Button(action: perform) {
            VStack(spacing: 5) {
                Image(systemName: action.symbol)
                    .font(.system(size: 18, weight: .regular))
                    .frame(height: 22)
                Text(action.title)
                    .font(.system(size: 11.5, weight: .medium))
                Text(shortcut)
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(.white.opacity(0.4))
            }
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 10)
            .background(.white.opacity(hovering ? 0.13 : 0.06), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .offset(y: hovering ? -1 : 0)
            .contentShape(Rectangle())
        }
        .buttonStyle(NotchPressStyle())
        .onHover { inside in
            withAnimation(.smooth(duration: 0.16)) { hovering = inside }
        }
    }
}

private struct NotchPressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.96 : 1)
            .animation(.spring(response: 0.25, dampingFraction: 0.7), value: configuration.isPressed)
    }
}

private struct NotchBusy: View {
    let notchSize: CGSize
    @State private var spin = false

    var body: some View {
        HStack {
            NotchMark()
                .frame(width: 15, height: 15)
            Spacer()
            Circle()
                .trim(from: 0, to: 0.62)
                .stroke(Color.brand, style: StrokeStyle(lineWidth: 2, lineCap: .round))
                .frame(width: 13, height: 13)
                .rotationEffect(.degrees(spin ? 360 : 0))
                .animation(.linear(duration: 0.9).repeatForever(autoreverses: false), value: spin)
                .onAppear { spin = true }
        }
        .padding(.horizontal, 14)
        .frame(height: notchSize.height)
    }
}

private struct NotchMark: View {
    var body: some View {
        Canvas { context, size in
            let side = min(size.width, size.height)
            let rect = CGRect(x: (size.width - side) / 2, y: (size.height - side) / 2, width: side, height: side)
            context.clip(to: Path(roundedRect: rect, cornerRadius: side * 0.25))
            var upper = Path()
            upper.move(to: CGPoint(x: rect.minX - side, y: rect.minY - side))
            upper.addLine(to: CGPoint(x: rect.minX + side * 0.926 + side, y: rect.minY - side))
            upper.addLine(to: CGPoint(x: rect.minX - side, y: rect.minY + side * 0.926 + side))
            context.fill(upper, with: .color(.white))
            var lower = Path()
            lower.move(to: CGPoint(x: rect.minX + side * 1.074 + side, y: rect.minY - side))
            lower.addLine(to: CGPoint(x: rect.maxX + side, y: rect.maxY + side))
            lower.addLine(to: CGPoint(x: rect.minX - side, y: rect.minY + side * 1.074 + side))
            context.fill(lower, with: .color(.white.opacity(0.4)))
        }
    }
}

private struct NotchResult: View {
    @Bindable var state: NotchState
    let controller: NotchController

    var body: some View {
        HStack(spacing: 12) {
            Group {
                if let image = state.image {
                    Image(nsImage: image)
                        .resizable()
                        .interpolation(.high)
                        .aspectRatio(contentMode: .fill)
                } else {
                    Color.white.opacity(0.1)
                }
            }
            .frame(width: 96, height: 60)
            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(.white.opacity(0.14), lineWidth: 0.5))
            .onDrag {
                guard let url = state.shot?.url else { return NSItemProvider() }
                return NSItemProvider(contentsOf: url) ?? NSItemProvider()
            }

            VStack(alignment: .leading, spacing: 8) {
                if let shot = state.shot {
                    NotchTypingText(target: shot.fileName)
                } else {
                    Text("Reading and naming…")
                        .font(.system(size: 12.5, weight: .medium))
                        .foregroundStyle(.white.opacity(0.5))
                }
                HStack(spacing: 6) {
                    NotchPill(title: "Copy", prominent: true) { controller.act(controller.onCopy) }
                    NotchPill(title: "Edit") { controller.act(controller.onEdit) }
                    NotchPill(title: "Beautify") { controller.act(controller.onBeautify) }
                }
                .disabled(state.shot == nil)
                .opacity(state.shot == nil ? 0.4 : 1)
            }
            Spacer(minLength: 0)
        }
        .padding(.top, state.notchSize.height + 2)
        .padding(.horizontal, 14)
    }
}

private struct NotchPill: View {
    let title: String
    var prominent = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 11.5, weight: .medium))
                .foregroundStyle(.white)
                .padding(.horizontal, 10)
                .frame(height: 24)
                .background(prominent ? AnyShapeStyle(Color.brand) : AnyShapeStyle(.white.opacity(0.1)), in: RoundedRectangle(cornerRadius: 7, style: .continuous))
                .contentShape(Rectangle())
        }
        .buttonStyle(NotchPressStyle())
    }
}

private struct NotchTypingText: View {
    let target: String
    @State private var shown = ""
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        HStack(spacing: 1) {
            Text(shown)
                .font(.system(size: 12.5, weight: .medium, design: .monospaced))
                .foregroundStyle(.white)
                .lineLimit(1)
                .truncationMode(.middle)
            if shown.count < target.count {
                Rectangle().fill(Color.brand).frame(width: 1.5, height: 14)
            }
        }
        .task(id: target) {
            guard !reduceMotion else {
                shown = target
                return
            }
            let common = shown.commonPrefix(with: target)
            for length in common.count...target.count {
                guard !Task.isCancelled else { return }
                shown = String(target.prefix(length))
                try? await Task.sleep(for: .milliseconds(22))
            }
        }
    }
}

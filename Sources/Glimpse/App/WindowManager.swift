import AppKit
import SwiftUI

@MainActor
final class WindowManager: NSObject, NSWindowDelegate {
    private var windows: [String: NSWindow] = [:]

    struct Style {
        var size: CGSize
        var minSize: CGSize? = nil
        var resizable = true
        var transparentTitlebar = true
        var hidesTitle = true
        var toolbarStyle: NSWindow.ToolbarStyle = .unified
    }

    func isOpen(_ id: String) -> Bool { windows[id] != nil }

    func show<Content: View>(id: String, title: String, style: Style, @ViewBuilder content: () -> Content) {
        if let window = windows[id] {
            window.makeKeyAndOrderFront(nil)
            NSApp.activate()
            return
        }
        let host = NSHostingController(rootView: content().environment(AppModel.shared).tint(.brand))
        host.sceneBridgingOptions = [.toolbars, .title]
        let window = NSWindow(contentViewController: host)
        var mask: NSWindow.StyleMask = [.titled, .closable, .miniaturizable, .fullSizeContentView]
        if style.resizable { mask.insert(.resizable) }
        window.styleMask = mask
        window.title = title
        window.titlebarAppearsTransparent = style.transparentTitlebar
        window.titleVisibility = style.hidesTitle ? .hidden : .visible
        window.toolbarStyle = style.toolbarStyle
        window.isReleasedWhenClosed = false
        window.delegate = self
        window.setContentSize(style.size)
        if let minSize = style.minSize { window.contentMinSize = minSize }
        window.center()
        window.setFrameAutosaveName("Glimpse.\(id.split(separator: ":").first ?? "")")
        windows[id] = window
        updateActivationPolicy()
        window.makeKeyAndOrderFront(nil)
        NSApp.activate()
    }

    func close(_ id: String) {
        windows[id]?.close()
    }

    func windowWillClose(_ notification: Notification) {
        guard let window = notification.object as? NSWindow,
              let id = windows.first(where: { $0.value === window })?.key
        else { return }
        windows[id] = nil
        DispatchQueue.main.async { self.updateActivationPolicy() }
    }

    private func updateActivationPolicy() {
        let policy: NSApplication.ActivationPolicy = windows.isEmpty ? .accessory : .regular
        if NSApp.activationPolicy() != policy { NSApp.setActivationPolicy(policy) }
        if policy == .regular { NSApp.activate() }
    }
}

struct AppIconImage: View {
    var size: CGFloat = 32
    var style: AppIconStyle?

    var body: some View {
        Image(nsImage: AppIcon.image(style ?? Preferences.shared.appIcon))
            .resizable()
            .interpolation(.high)
            .frame(width: size, height: size)
    }
}

struct PrimaryPillStyle: ButtonStyle {
    @Environment(\.isEnabled) private var enabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 13, weight: .semibold))
            .foregroundStyle(Color(nsColor: .windowBackgroundColor))
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
            .background(Capsule().fill(Color.primary.opacity(configuration.isPressed ? 0.75 : 0.92)))
            .opacity(enabled ? 1 : 0.35)
            .contentShape(Capsule())
    }
}

extension ButtonStyle where Self == PrimaryPillStyle {
    static var primaryPill: PrimaryPillStyle { PrimaryPillStyle() }
}

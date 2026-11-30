import AppKit
import ScreenCaptureKit

struct FrozenScreen {
    let screen: NSScreen
    let displayID: CGDirectDisplayID
    let image: CGImage
}

struct WindowInfo: Equatable {
    let id: CGWindowID
    let frame: CGRect
    let app: String
    let pid: pid_t
    let title: String?
}

struct CaptureContext: Sendable {
    var app: String?
    var bundleID: String?
    var windowTitle: String?
}

enum CaptureError: LocalizedError {
    case noDisplay
    case noPermission

    var errorDescription: String? {
        switch self {
        case .noDisplay: "No display to capture."
        case .noPermission: "Glimpse needs permission to record the screen."
        }
    }
}

@MainActor
enum ScreenCapturer {
    static var hasPermission: Bool { CGPreflightScreenCaptureAccess() }

    static func requestPermission() {
        CGRequestScreenCaptureAccess()
    }

    static func displayID(of screen: NSScreen) -> CGDirectDisplayID {
        (screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value ?? CGMainDisplayID()
    }

    static var screenUnderMouse: NSScreen {
        let location = NSEvent.mouseLocation
        return NSScreen.screens.first { $0.frame.contains(location) } ?? NSScreen.main ?? NSScreen.screens[0]
    }

    static func cgToAppKit(_ rect: CGRect) -> CGRect {
        let primaryHeight = NSScreen.screens.first?.frame.height ?? 0
        return CGRect(x: rect.minX, y: primaryHeight - rect.maxY, width: rect.width, height: rect.height)
    }

    static func displayLocalRect(_ rect: CGRect, on screen: NSScreen) -> CGRect {
        CGRect(
            x: rect.minX - screen.frame.minX,
            y: screen.frame.maxY - rect.maxY,
            width: rect.width,
            height: rect.height
        )
    }

    private static func content() async throws -> SCShareableContent {
        try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)
    }

    private static func filter(_ display: SCDisplay, in content: SCShareableContent) -> SCContentFilter {
        let own = content.applications.filter { $0.processID == ProcessInfo.processInfo.processIdentifier }
        return SCContentFilter(display: display, excludingApplications: own, exceptingWindows: [])
    }

    private static func configuration(size: CGSize, scale: CGFloat, sourceRect: CGRect?) -> SCStreamConfiguration {
        let configuration = SCStreamConfiguration()
        if let sourceRect { configuration.sourceRect = sourceRect }
        configuration.width = Int((size.width * scale).rounded())
        configuration.height = Int((size.height * scale).rounded())
        configuration.showsCursor = false
        configuration.captureResolution = .best
        configuration.colorSpaceName = CGColorSpace.sRGB
        return configuration
    }

    static func freezeAll() async throws -> [FrozenScreen] {
        let content = try await content()
        let jobs: [(NSScreen, SCDisplay)] = NSScreen.screens.compactMap { screen in
            let id = displayID(of: screen)
            guard let display = content.displays.first(where: { $0.displayID == id }) else { return nil }
            return (screen, display)
        }
        guard !jobs.isEmpty else { throw CaptureError.noDisplay }
        let tasks = jobs.map { screen, display in
            Task { @MainActor () -> FrozenScreen? in
                let configuration = configuration(size: screen.frame.size, scale: screen.backingScaleFactor, sourceRect: nil)
                guard let image = try? await SCScreenshotManager.captureImage(
                    contentFilter: filter(display, in: content), configuration: configuration
                ) else { return nil }
                return FrozenScreen(screen: screen, displayID: display.displayID, image: image)
            }
        }
        var frozen: [FrozenScreen] = []
        for task in tasks {
            if let screen = await task.value { frozen.append(screen) }
        }
        guard !frozen.isEmpty else { throw CaptureError.noPermission }
        return frozen
    }

    static func capture(screen: NSScreen, rect: CGRect? = nil) async throws -> CGImage {
        let content = try await content()
        let id = displayID(of: screen)
        guard let display = content.displays.first(where: { $0.displayID == id }) else { throw CaptureError.noDisplay }
        let local = rect.map { displayLocalRect($0, on: screen) }
        let configuration = configuration(
            size: local?.size ?? screen.frame.size, scale: screen.backingScaleFactor, sourceRect: local
        )
        return try await SCScreenshotManager.captureImage(contentFilter: filter(display, in: content), configuration: configuration)
    }

    static func regionCapturer(screen: NSScreen, rect: CGRect) async throws -> () async -> CGImage? {
        let content = try await content()
        let id = displayID(of: screen)
        guard let display = content.displays.first(where: { $0.displayID == id }) else { throw CaptureError.noDisplay }
        let filter = filter(display, in: content)
        let configuration = configuration(
            size: rect.size, scale: screen.backingScaleFactor, sourceRect: displayLocalRect(rect, on: screen)
        )
        return {
            try? await SCScreenshotManager.captureImage(contentFilter: filter, configuration: configuration)
        }
    }

    static func captureWindow(id: CGWindowID) async -> CGImage? {
        guard let content = try? await content(),
              let window = content.windows.first(where: { $0.windowID == id })
        else { return nil }
        let filter = SCContentFilter(desktopIndependentWindow: window)
        let frame = cgToAppKit(window.frame)
        let center = CGPoint(x: frame.midX, y: frame.midY)
        let scale = NSScreen.screens.first { $0.frame.contains(center) }?.backingScaleFactor ?? CGFloat(filter.pointPixelScale)
        let configuration = configuration(size: filter.contentRect.size, scale: scale, sourceRect: nil)
        configuration.ignoreShadowsSingleWindow = false
        configuration.shouldBeOpaque = false
        return try? await SCScreenshotManager.captureImage(contentFilter: filter, configuration: configuration)
    }

    static func windows() -> [WindowInfo] {
        let options: CGWindowListOption = [.optionOnScreenOnly, .excludeDesktopElements]
        guard let list = CGWindowListCopyWindowInfo(options, kCGNullWindowID) as? [[String: Any]] else { return [] }
        let ownPID = ProcessInfo.processInfo.processIdentifier
        let ignoredOwners: Set<String> = ["Window Server", "Dock", "Control Center", "Notification Center", "Spotlight"]
        return list.compactMap { entry in
            guard let id = entry[kCGWindowNumber as String] as? CGWindowID,
                  let layer = entry[kCGWindowLayer as String] as? Int, (0..<24).contains(layer),
                  let pid = entry[kCGWindowOwnerPID as String] as? pid_t, pid != ownPID,
                  let boundsDictionary = entry[kCGWindowBounds as String] as? NSDictionary,
                  let bounds = CGRect(dictionaryRepresentation: boundsDictionary),
                  bounds.width > 40, bounds.height > 30
            else { return nil }
            let alpha = entry[kCGWindowAlpha as String] as? Double ?? 1
            let owner = entry[kCGWindowOwnerName as String] as? String ?? ""
            guard alpha > 0.05, !ignoredOwners.contains(owner) else { return nil }
            let title = (entry[kCGWindowName as String] as? String).flatMap { $0.isEmpty ? nil : $0 }
            return WindowInfo(id: id, frame: cgToAppKit(bounds), app: owner, pid: pid, title: title)
        }
    }

    static func frontContext() -> CaptureContext {
        let windows = windows()
        let frontPID = NSWorkspace.shared.frontmostApplication?.processIdentifier
        let ownPID = ProcessInfo.processInfo.processIdentifier
        let window = windows.first { $0.pid == frontPID && frontPID != ownPID } ?? windows.first
        return context(for: window)
    }

    static func context(for window: WindowInfo?) -> CaptureContext {
        guard let window else { return CaptureContext() }
        let application = NSRunningApplication(processIdentifier: window.pid)
        return CaptureContext(
            app: application?.localizedName ?? window.app,
            bundleID: application?.bundleIdentifier,
            windowTitle: window.title
        )
    }
}

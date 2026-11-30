import AppKit
import GlimpseCore
import Observation
import os
import SwiftUI

let log = Logger(subsystem: "dissi.glimpse", category: "app")

@MainActor
@Observable
final class AppModel {
    static let shared = AppModel()

    let prefs = Preferences.shared
    @ObservationIgnored let windows = WindowManager()
    @ObservationIgnored let preview = PreviewController()
    @ObservationIgnored let notch = NotchController()
    @ObservationIgnored private(set) var store: ShotStore?
    @ObservationIgnored private var pipeline: Pipeline?
    @ObservationIgnored private var watcher: FolderWatcher?
    @ObservationIgnored private var tidyTimer: Timer?
    @ObservationIgnored private var selection: SelectionSession?
    @ObservationIgnored private var scrollSession: ScrollCaptureSession?
    @ObservationIgnored private var inFlight: Set<String> = []
    @ObservationIgnored private var lastArea: (rect: CGRect, screen: NSScreen)?

    private(set) var recent: [Shot] = []
    private(set) var total = 0
    private(set) var revision = 0
    private(set) var lastCaptured: Shot?
    private(set) var startupError: String?
    var hasPermission = ScreenCapturer.hasPermission
    var canRepeatArea: Bool { lastAreaAvailable }
    private var lastAreaAvailable = false

    @ObservationIgnored lazy var library = LibraryModel(app: self)

    func start() {
        Paths.ensure()
        do {
            let store = try ShotStore(url: Paths.database)
            self.store = store
            pipeline = Pipeline(store: store)
        } catch {
            startupError = "\(error)"
        }
        if prefs.appIcon != .classic { AppIcon.apply(prefs.appIcon) }
        registerShortcuts()
        configurePreview()
        restartWatcher()
        tidyTimer = Timer.scheduledTimer(withTimeInterval: 1800, repeats: true) { _ in
            Task { @MainActor in await AppModel.shared.maintain() }
        }
        Task { await maintain() }
        if !prefs.onboarded { showOnboarding() }
    }

    private func registerShortcuts() {
        let hotKeys = HotKeyCenter.shared
        hotKeys.register(keyCode: Shortcut.area.keyCode, modifiers: Shortcut.area.modifiers) { AppModel.shared.captureArea() }
        hotKeys.register(keyCode: Shortcut.screen.keyCode, modifiers: Shortcut.screen.modifiers) { AppModel.shared.captureScreen() }
        hotKeys.register(keyCode: Shortcut.window.keyCode, modifiers: Shortcut.window.modifiers) { AppModel.shared.captureWindow() }
        hotKeys.register(keyCode: Shortcut.scroll.keyCode, modifiers: Shortcut.scroll.modifiers) { AppModel.shared.captureScrolling() }
        hotKeys.register(keyCode: Shortcut.library.keyCode, modifiers: Shortcut.library.modifiers) { AppModel.shared.openLibrary() }
    }

    private func configurePreview() {
        preview.onCopy = { shot in AppModel.shared.copy(shot) }
        preview.onEdit = { shot in AppModel.shared.openEditor(shot) }
        preview.onBeautify = { shot in AppModel.shared.openBeautify(shot) }
        preview.onOpen = { shot in AppModel.shared.openLibrary(selecting: shot) }
        notch.onCopy = { shot in AppModel.shared.copy(shot) }
        notch.onEdit = { shot in AppModel.shared.openEditor(shot) }
        notch.onBeautify = { shot in AppModel.shared.openBeautify(shot) }
        notch.onOpen = { shot in
            if let shot { AppModel.shared.openLibrary(selecting: shot) } else { AppModel.shared.openLibrary() }
        }
        notch.onCapture = { action in
            switch action {
            case .area: AppModel.shared.captureArea()
            case .window: AppModel.shared.captureWindow()
            case .screen: AppModel.shared.captureScreen()
            case .scrolling: AppModel.shared.captureScrolling()
            case .timer: AppModel.shared.captureWithTimer()
            }
        }
        notch.enable(prefs.useNotch)
    }

    func refresh() async {
        guard let store else { return }
        recent = (try? await store.recent(limit: 9)) ?? []
        total = (try? await store.count()) ?? 0
        revision += 1
    }

    // MARK: Capture

    private func ensurePermission() -> Bool {
        hasPermission = ScreenCapturer.hasPermission
        guard hasPermission else {
            ScreenCapturer.requestPermission()
            showOnboarding()
            return false
        }
        return true
    }

    func captureArea() { beginSelection(.area) }
    func captureWindow() { beginSelection(.window) }
    func captureScrolling() { beginSelection(.scrollArea) }

    private func beginSelection(_ mode: SelectionMode) {
        guard selection == nil, scrollSession == nil, ensurePermission() else { return }
        dismissMenu()
        let context = ScreenCapturer.frontContext()
        let windowList = ScreenCapturer.windows()
        Task {
            do {
                let frozen = try await ScreenCapturer.freezeAll()
                let session = SelectionSession(frozen: frozen, windows: windowList, mode: mode) { result in
                    AppModel.shared.finishSelection(result, context: context)
                }
                selection = session
                session.begin()
            } catch {
                hasPermission = ScreenCapturer.hasPermission
                if !hasPermission { showOnboarding() }
            }
        }
    }

    private func finishSelection(_ result: SelectionResult?, context: CaptureContext) {
        selection = nil
        guard let result else { return }
        switch result.kind {
        case .area:
            lastArea = (result.globalRect, result.screen)
            lastAreaAvailable = true
            deliver(result.image, context: context, source: .capture)
        case .window(let info):
            Task {
                let image = await ScreenCapturer.captureWindow(id: info.id) ?? result.image
                deliver(image, context: ScreenCapturer.context(for: info), source: .capture)
            }
        case .scrollArea:
            let session = ScrollCaptureSession(rect: result.globalRect, screen: result.screen) { image in
                AppModel.shared.scrollSession = nil
                if let image { AppModel.shared.deliver(image, context: context, source: .scroll) }
            }
            scrollSession = session
            session.start()
        }
    }

    func captureScreen() {
        guard ensurePermission() else { return }
        dismissMenu()
        let context = ScreenCapturer.frontContext()
        let screen = ScreenCapturer.screenUnderMouse
        Task {
            try? await Task.sleep(for: .milliseconds(120))
            guard let image = try? await ScreenCapturer.capture(screen: screen) else { return }
            deliver(image, context: context, source: .capture)
        }
    }

    func repeatLastArea() {
        guard let lastArea, ensurePermission() else { return }
        dismissMenu()
        let context = ScreenCapturer.frontContext()
        Task {
            try? await Task.sleep(for: .milliseconds(120))
            guard let image = try? await ScreenCapturer.capture(screen: lastArea.screen, rect: lastArea.rect) else { return }
            deliver(image, context: context, source: .capture)
        }
    }

    func captureWithTimer() {
        guard ensurePermission() else { return }
        dismissMenu()
        Task {
            await Countdown.run(seconds: prefs.selfTimerSeconds)
            captureScreen()
        }
    }

    private func dismissMenu() {
        for window in NSApp.windows where window.className.contains("MenuBarExtra") && window.isVisible {
            window.close()
        }
    }

    private func playShutter() {
        guard prefs.playSound else { return }
        let path = "/System/Library/Components/CoreAudio.component/Contents/SharedSupport/SystemSounds/system/Grab.aif"
        let sound = NSSound(contentsOfFile: path, byReference: true) ?? NSSound(named: "Pop")
        sound?.volume = 0.6
        sound?.play()
    }

    func deliver(_ image: CGImage, context: CaptureContext, source: ShotSource) {
        guard let pipeline else { return }
        playShutter()
        let inNotch = prefs.showPreview && notch.handles(screen: ScreenCapturer.screenUnderMouse)
        if inNotch {
            notch.show(image: image)
        } else if prefs.showPreview {
            preview.show(image: image)
        }
        if prefs.copyAfterCapture, !prefs.safeCopy { Clipboard.copy(image: image) }
        let naming = prefs.naming
        let folder = prefs.saveFolder
        let copyAfter = prefs.copyAfterCapture && prefs.safeCopy
        Task {
            do {
                let result = try await pipeline.ingest(
                    image: image, context: context, source: source, folder: folder, naming: naming, date: Date()
                )
                if copyAfter { Clipboard.copy(image: Redactor.redact(image, boxes: result.boxes.sensitive)) }
                preview.update(result.shot, refining: naming.smart)
                notch.update(result.shot)
                lastCaptured = result.shot
                await refresh()
                if naming.smart {
                    let refined = await pipeline.refineName(result.shot, naming: naming)
                    preview.update(refined ?? result.shot)
                    notch.update(refined ?? result.shot)
                    if let refined {
                        lastCaptured = refined
                        await refresh()
                    }
                }
            } catch {
                log.error("capture failed: \(error.localizedDescription, privacy: .public)")
                preview.dismiss()
                notch.dismiss()
            }
        }
    }

    // MARK: Watching and tidying

    func restartWatcher() {
        watcher?.stop()
        watcher = nil
        guard prefs.watchSystemScreenshots else { return }
        let folders = Set([Paths.desktop.path, Paths.systemScreenshotFolder.path, prefs.saveFolder.path])
        let watcher = FolderWatcher(paths: Array(folders)) { paths in
            AppModel.shared.handleFolderEvents(paths)
        }
        watcher.start()
        log.info("watching \(folders.sorted().joined(separator: ", "), privacy: .public)")
        self.watcher = watcher
    }

    private func handleFolderEvents(_ paths: [String]) {
        log.debug("folder events: \(paths.count, privacy: .public)")
        for path in Set(paths) {
            let url = URL(fileURLWithPath: path)
            let name = url.lastPathComponent
            guard !name.hasPrefix("."), ImageFile.imageExtensions.contains(url.pathExtension.lowercased()),
                  !inFlight.contains(path), FileManager.default.fileExists(atPath: path),
                  Namer.isSystemScreenshotName(name) || FolderWatcher.isScreenCapture(path)
            else { continue }
            inFlight.insert(path)
            log.info("ingesting \(name, privacy: .public)")
            let context = ScreenCapturer.frontContext()
            Task {
                defer { inFlight.remove(path) }
                try? await Task.sleep(for: .milliseconds(600))
                guard let pipeline, FileManager.default.fileExists(atPath: path) else { return }
                let naming = prefs.naming
                let shot: Shot
                do {
                    guard let ingested = try await pipeline.ingestFile(url, context: context, naming: naming) else { return }
                    shot = ingested
                } catch {
                    log.error("ingest failed for \(name, privacy: .public): \(error.localizedDescription, privacy: .public)")
                    return
                }
                lastCaptured = shot
                await refresh()
                if naming.smart, let refined = await pipeline.refineName(shot, naming: naming) {
                    lastCaptured = refined
                    await refresh()
                }
            }
        }
    }

    func maintain() async {
        guard let store else { return }
        if let rows = try? await store.paths() {
            let missing = rows.filter { !FileManager.default.fileExists(atPath: $0.path) }.map(\.id)
            try? await store.delete(ids: missing)
        }
        if prefs.tidyEnabled, let shots = try? await store.all() {
            let cutoff = Date().addingTimeInterval(-Double(prefs.tidyAfterHours) * 3600)
            let formatter = DateFormatter()
            formatter.dateFormat = "yyyy-MM"
            for shot in shots where shot.created < cutoff && Paths.isDirectChild(shot.path, of: Paths.desktop) {
                let folder = Paths.library.appendingPathComponent(formatter.string(from: shot.created), isDirectory: true)
                guard let moved = try? FileOps.move(shot.url, into: folder) else { continue }
                try? await store.move(id: shot.id, to: moved.path)
            }
        }
        await refresh()
    }

    // MARK: Actions

    func image(for shot: Shot) -> CGImage? {
        ImageFile.load(shot.url)
    }

    func copy(_ shot: Shot, safe: Bool? = nil) {
        guard let image = image(for: shot) else { return }
        let redact = safe ?? prefs.safeCopy
        Task {
            if redact, shot.sensitiveCount > 0, let boxes = try? await store?.boxes(id: shot.id) {
                Clipboard.copy(image: Redactor.redact(image, boxes: boxes.sensitive))
            } else {
                Clipboard.copy(image: image)
            }
            try? await store?.markOpened(id: shot.id)
        }
    }

    func copyText(_ shot: Shot) {
        Clipboard.copy(text: shot.text)
    }

    func reveal(_ shots: [Shot]) {
        NSWorkspace.shared.activateFileViewerSelecting(shots.map(\.url))
    }

    func open(_ shot: Shot) {
        NSWorkspace.shared.open(shot.url)
        Task { try? await store?.markOpened(id: shot.id) }
    }

    func rename(_ shot: Shot, to name: String) async -> Shot? {
        guard let store, let url = try? FileOps.rename(shot.url, to: name) else { return nil }
        try? await store.move(id: shot.id, to: url.path)
        await refresh()
        return try? await store.shot(id: shot.id)
    }

    func trash(_ shots: [Shot]) async {
        guard let store, !shots.isEmpty else { return }
        _ = try? await NSWorkspace.shared.recycle(shots.map(\.url))
        try? await store.delete(ids: shots.filter { !FileManager.default.fileExists(atPath: $0.path) }.map(\.id))
        await refresh()
    }

    func markOpened(_ shot: Shot) {
        Task { try? await store?.markOpened(id: shot.id) }
    }

    func saveEdited(_ shot: Shot, image: CGImage) async -> Shot? {
        guard let pipeline else { return nil }
        do {
            try ImageFile.writePNG(image, to: shot.url)
        } catch {
            return nil
        }
        ThumbnailCache.shared.invalidate(shot.url)
        let updated = try? await pipeline.reindex(shot, image: image)
        await refresh()
        return updated
    }

    func saveCopy(of shot: Shot, image: CGImage, suffix: String) async -> Shot? {
        guard let pipeline else { return nil }
        let url = FileOps.unique(shot.url.deletingLastPathComponent().appendingPathComponent("\(shot.name)-\(suffix).png"))
        guard (try? ImageFile.writePNG(image, to: url)) != nil else { return nil }
        let context = CaptureContext(app: shot.app, bundleID: shot.bundleID, windowTitle: shot.windowTitle)
        let naming = NamingSettings(style: .clean, template: "", smart: false)
        let result = try? await pipeline.ingestFile(url, context: context, naming: naming)
        await refresh()
        return result
    }

    // MARK: Windows

    func openLibrary(query: String? = nil, selecting shot: Shot? = nil) {
        dismissMenu()
        if let query { library.queryText = query }
        if let shot { library.reveal(shot) }
        windows.show(id: "library", title: "Glimpse", style: .init(size: CGSize(width: 1160, height: 740), minSize: CGSize(width: 760, height: 480))) {
            LibraryView(library: library)
        }
    }

    func openEditor(_ shot: Shot) {
        guard let image = image(for: shot) else { return }
        dismissMenu()
        markOpened(shot)
        let document = EditorDocument(shot: shot, image: image)
        Task { document.words = (try? await store?.boxes(id: shot.id))?.words ?? [] }
        windows.show(id: "editor:\(shot.id)", title: shot.name, style: .init(size: CGSize(width: 1100, height: 760), minSize: CGSize(width: 640, height: 420))) {
            EditorView(document: document)
        }
    }

    func openBeautify(_ shot: Shot) {
        guard let image = image(for: shot) else { return }
        dismissMenu()
        markOpened(shot)
        let model = BeautifyModel(shot: shot, image: image)
        windows.show(id: "beautify:\(shot.id)", title: "Beautify", style: .init(size: CGSize(width: 1080, height: 700), minSize: CGSize(width: 760, height: 520))) {
            BeautifyView(model: model)
        }
    }

    func openBugReport(_ shot: Shot) {
        dismissMenu()
        markOpened(shot)
        let model = BugReportModel(shot: shot)
        windows.show(id: "bug:\(shot.id)", title: "Bug report", style: .init(size: CGSize(width: 860, height: 640), minSize: CGSize(width: 680, height: 520))) {
            BugReportView(model: model)
        }
    }

    func openSettings() {
        dismissMenu()
        windows.show(id: "settings", title: "Settings", style: .init(size: CGSize(width: 760, height: 540), minSize: CGSize(width: 720, height: 500), hidesTitle: false)) {
            SettingsView()
        }
    }

    func showOnboarding() {
        dismissMenu()
        windows.show(id: "onboarding", title: "Welcome", style: .init(size: CGSize(width: 760, height: 560), resizable: false)) {
            OnboardingView()
        }
    }

    func closeOnboarding() {
        prefs.onboarded = true
        windows.close("onboarding")
    }

    func relaunch() {
        let path = Bundle.main.bundlePath
        let task = Process()
        task.executableURL = URL(fileURLWithPath: "/bin/sh")
        task.arguments = ["-c", "sleep 0.6; /usr/bin/open \"\(path)\""]
        try? task.run()
        NSApp.terminate(nil)
    }
}

import CoreGraphics
import Foundation
import GlimpseCore

actor Pipeline {
    let store: ShotStore

    init(store: ShotStore) {
        self.store = store
    }

    func ingest(
        image: CGImage, context: CaptureContext, source: ShotSource, folder: URL, naming: NamingSettings, date: Date
    ) async throws -> (shot: Shot, boxes: ShotBoxes) {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let stamp = "\(Namer.dateString(date)) at \(Namer.timeString(date))"
        let temporary = FileOps.unique(folder.appendingPathComponent("Glimpse \(stamp).png"))
        try ImageFile.writePNG(image, to: temporary)
        return try await process(url: temporary, image: image, context: context, source: source, naming: naming, date: date)
    }

    func ingestFile(_ url: URL, context: CaptureContext, naming: NamingSettings) async throws -> Shot? {
        guard try await !store.contains(path: url.path), let image = ImageFile.load(url) else { return nil }
        let date = (try? url.resourceValues(forKeys: [.creationDateKey]).creationDate) ?? Date()
        return try await process(url: url, image: image, context: context, source: .folder, naming: naming, date: date).shot
    }

    private func process(
        url: URL, image: CGImage, context: CaptureContext, source: ShotSource, naming: NamingSettings, date: Date
    ) async throws -> (shot: Shot, boxes: ShotBoxes) {
        let recognized = (try? TextRecognizer.recognize(image)) ?? RecognizedText(boxes: .empty)
        let input = NamingInput(lines: recognized.lines, app: context.app, windowTitle: context.windowTitle, date: date)
        let name = Namer.fileName(base: Namer.baseName(input), input: input, style: naming.style, template: naming.template)
        let finalURL = (try? FileOps.rename(url, to: name)) ?? url
        let shot = try await store.insert(ShotDraft(
            path: finalURL.path, created: date, app: context.app, bundleID: context.bundleID,
            windowTitle: context.windowTitle, host: Namer.host(in: input), width: image.width, height: image.height,
            text: recognized.fullText, boxes: recognized.boxes, hash: ImageHash.dHash(image), source: source
        ))
        return (shot, recognized.boxes)
    }

    func refineName(_ shot: Shot, naming: NamingSettings) async -> Shot? {
        guard naming.smart,
              let words = await SmartNamer.name(app: shot.app, title: shot.windowTitle, host: shot.host, text: shot.text)
        else { return nil }
        let input = NamingInput(lines: [], app: shot.app, windowTitle: shot.windowTitle, date: shot.created)
        let name = Namer.fileName(base: words, input: input, style: naming.style, template: naming.template)
        guard let current = try? await store.shot(id: shot.id), current.path == shot.path, name != current.name,
              FileManager.default.fileExists(atPath: current.path),
              let url = try? FileOps.rename(current.url, to: name)
        else { return nil }
        try? await store.move(id: shot.id, to: url.path)
        return try? await store.shot(id: shot.id)
    }

    func reindex(_ shot: Shot, image: CGImage) async throws -> Shot? {
        let recognized = (try? TextRecognizer.recognize(image)) ?? RecognizedText(boxes: .empty)
        try await store.replaceContent(
            id: shot.id, text: recognized.fullText, boxes: recognized.boxes, hash: ImageHash.dHash(image),
            width: image.width, height: image.height
        )
        return try await store.shot(id: shot.id)
    }
}

import AppKit
import SwiftUI

final class ThumbnailCache: @unchecked Sendable {
    static let shared = ThumbnailCache()

    private let cache = NSCache<NSString, NSImage>()
    private let lock = NSLock()
    private var versions: [String: Int] = [:]

    private init() {
        cache.countLimit = 800
    }

    private func key(_ url: URL, _ maxPixel: Int) -> NSString {
        lock.lock()
        let version = versions[url.path, default: 0]
        lock.unlock()
        return "\(url.path)#\(maxPixel)#\(version)" as NSString
    }

    func cached(_ url: URL, maxPixel: Int) -> NSImage? {
        cache.object(forKey: key(url, maxPixel))
    }

    func load(_ url: URL, maxPixel: Int) async -> NSImage? {
        let cacheKey = key(url, maxPixel)
        if let image = cache.object(forKey: cacheKey) { return image }
        let image = await Task.detached(priority: .userInitiated) { () -> NSImage? in
            guard let thumbnail = ImageFile.thumbnail(url, maxPixel: maxPixel) else { return nil }
            return NSImage(cgImage: thumbnail, size: NSSize(width: thumbnail.width, height: thumbnail.height))
        }.value
        if let image { cache.setObject(image, forKey: cacheKey) }
        return image
    }

    func invalidate(_ url: URL) {
        lock.lock()
        versions[url.path, default: 0] += 1
        lock.unlock()
    }
}

struct ThumbnailView: View {
    let url: URL
    var maxPixel: Int = 480
    var contentMode: ContentMode = .fit
    var revision: Int = 0

    @State private var image: NSImage?

    var body: some View {
        ZStack {
            if let image {
                Image(nsImage: image)
                    .resizable()
                    .interpolation(.high)
                    .aspectRatio(contentMode: contentMode)
                    .transition(.opacity)
            } else {
                Rectangle().fill(.quaternary.opacity(0.4))
            }
        }
        .task(id: "\(url.path)#\(revision)") {
            if let cached = ThumbnailCache.shared.cached(url, maxPixel: maxPixel) {
                image = cached
                return
            }
            let loaded = await ThumbnailCache.shared.load(url, maxPixel: maxPixel)
            withAnimation(.easeOut(duration: 0.18)) { image = loaded }
        }
    }
}

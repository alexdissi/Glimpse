import AppKit

@MainActor
enum Clipboard {
    private final class ImageProvider: NSObject, NSPasteboardItemDataProvider {
        let image: CGImage

        init(image: CGImage) {
            self.image = image
        }

        func pasteboard(_ pasteboard: NSPasteboard?, item: NSPasteboardItem, provideDataForType type: NSPasteboard.PasteboardType) {
            switch type {
            case .png:
                if let data = ImageFile.pngData(image) { item.setData(data, forType: .png) }
            case .tiff:
                if let data = NSBitmapImageRep(cgImage: image).tiffRepresentation { item.setData(data, forType: .tiff) }
            default:
                break
            }
        }
    }

    private static var providers: [ImageProvider] = []

    static func copy(image: CGImage) {
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        let provider = ImageProvider(image: image)
        providers = [provider]
        let item = NSPasteboardItem()
        item.setDataProvider(provider, forTypes: [.png, .tiff])
        pasteboard.writeObjects([item])
    }

    static func copy(text: String) {
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.setString(text, forType: .string)
    }
}

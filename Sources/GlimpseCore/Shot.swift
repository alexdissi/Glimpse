import CoreGraphics
import Foundation

public enum ShotSource: Int, Sendable, Codable, CaseIterable {
    case capture = 0
    case folder = 1
    case scroll = 2
}

public struct TextBox: Codable, Hashable, Sendable {
    public var text: String
    public var rect: CGRect

    public init(text: String, rect: CGRect) {
        self.text = text
        self.rect = rect
    }
}

public struct ShotBoxes: Codable, Hashable, Sendable {
    public var lines: [TextBox]
    public var words: [TextBox]
    public var sensitive: [TextBox]

    public init(lines: [TextBox] = [], words: [TextBox] = [], sensitive: [TextBox] = []) {
        self.lines = lines
        self.words = words
        self.sensitive = sensitive
    }

    public static let empty = ShotBoxes()
}

public struct Shot: Identifiable, Hashable, Sendable {
    public var id: Int64
    public var path: String
    public var created: Date
    public var app: String?
    public var bundleID: String?
    public var windowTitle: String?
    public var host: String?
    public var width: Int
    public var height: Int
    public var text: String
    public var opened: Bool
    public var hash: UInt64
    public var source: ShotSource
    public var sensitiveCount: Int

    public init(
        id: Int64, path: String, created: Date, app: String?, bundleID: String?, windowTitle: String?,
        host: String?, width: Int, height: Int, text: String, opened: Bool, hash: UInt64,
        source: ShotSource, sensitiveCount: Int
    ) {
        self.id = id
        self.path = path
        self.created = created
        self.app = app
        self.bundleID = bundleID
        self.windowTitle = windowTitle
        self.host = host
        self.width = width
        self.height = height
        self.text = text
        self.opened = opened
        self.hash = hash
        self.source = source
        self.sensitiveCount = sensitiveCount
    }

    public var url: URL { URL(fileURLWithPath: path) }
    public var name: String { url.deletingPathExtension().lastPathComponent }
    public var fileName: String { url.lastPathComponent }
    public var pixelSize: CGSize { CGSize(width: width, height: height) }
}

public struct ShotDraft: Sendable {
    public var path: String
    public var created: Date
    public var app: String?
    public var bundleID: String?
    public var windowTitle: String?
    public var host: String?
    public var width: Int
    public var height: Int
    public var text: String
    public var boxes: ShotBoxes
    public var hash: UInt64
    public var source: ShotSource

    public init(
        path: String, created: Date, app: String?, bundleID: String?, windowTitle: String?, host: String?,
        width: Int, height: Int, text: String, boxes: ShotBoxes, hash: UInt64, source: ShotSource
    ) {
        self.path = path
        self.created = created
        self.app = app
        self.bundleID = bundleID
        self.windowTitle = windowTitle
        self.host = host
        self.width = width
        self.height = height
        self.text = text
        self.boxes = boxes
        self.hash = hash
        self.source = source
    }
}

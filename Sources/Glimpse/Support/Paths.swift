import AppKit
import Foundation

enum Paths {
    static let applicationSupport: URL = {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        return base.appendingPathComponent("Glimpse", isDirectory: true)
    }()

    static let database = applicationSupport.appendingPathComponent("library.sqlite")

    static let library: URL = {
        let pictures = FileManager.default.urls(for: .picturesDirectory, in: .userDomainMask)[0]
        return pictures.appendingPathComponent("Glimpse", isDirectory: true)
    }()

    static let desktop = FileManager.default.urls(for: .desktopDirectory, in: .userDomainMask)[0]

    static var systemScreenshotFolder: URL {
        guard let location = UserDefaults(suiteName: "com.apple.screencapture")?.string(forKey: "location"),
              !location.isEmpty
        else { return desktop }
        let expanded = (location as NSString).expandingTildeInPath
        var isDirectory: ObjCBool = false
        guard FileManager.default.fileExists(atPath: expanded, isDirectory: &isDirectory), isDirectory.boolValue else {
            return desktop
        }
        return URL(fileURLWithPath: expanded, isDirectory: true)
    }

    static func ensure() {
        for folder in [applicationSupport, library] {
            try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        }
    }

    static func isDirectChild(_ path: String, of folder: URL) -> Bool {
        URL(fileURLWithPath: path).deletingLastPathComponent().standardizedFileURL.path == folder.standardizedFileURL.path
    }

    static func displayName(of folder: URL) -> String {
        if folder.standardizedFileURL == desktop.standardizedFileURL { return "Desktop" }
        if folder.standardizedFileURL == library.standardizedFileURL { return "Pictures › Glimpse" }
        return FileManager.default.displayName(atPath: folder.path)
    }
}

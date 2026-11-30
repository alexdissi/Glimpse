import CoreGraphics
import Foundation
import Testing
@testable import GlimpseCore

@Suite struct NamerTests {
    @Test func usesSiteAndPageTitle() {
        let input = NamingInput(
            lines: [], app: "Safari", windowTitle: "Pricing – Stripe — stripe.com", date: Date()
        )
        #expect(Namer.baseName(input) == "stripe-pricing")
    }

    @Test func fallsBackToHeadline() {
        let lines = [
            TextBox(text: "File Edit View Window Help", rect: CGRect(x: 0, y: 0.0, width: 1, height: 0.02)),
            TextBox(text: "Understanding Ownership", rect: CGRect(x: 0, y: 0.1, width: 0.6, height: 0.06)),
            TextBox(text: "small body text about memory", rect: CGRect(x: 0, y: 0.3, width: 0.6, height: 0.015)),
            TextBox(text: "doc.rust-lang.org/book", rect: CGRect(x: 0, y: 0.04, width: 0.3, height: 0.015)),
        ]
        let input = NamingInput(lines: lines, app: "Arc", windowTitle: nil, date: Date())
        #expect(Namer.baseName(input) == "rust-lang-understanding-ownership")
    }

    @Test func keepsNonLatinLetters() {
        #expect(Namer.slug("Википедия Москва") == "википедия-москва")
        #expect(Namer.slug("Café   crème!!") == "cafe-creme")
    }

    @Test func appliesStyles() {
        let date = Calendar.current.date(from: DateComponents(year: 2026, month: 11, day: 27, hour: 9, minute: 5))!
        let input = NamingInput(lines: [], app: "Google Chrome", windowTitle: nil, date: date)
        #expect(Namer.fileName(base: "stripe-pricing", input: input, style: .dated, template: "") == "2026-11-27-stripe-pricing")
        #expect(Namer.fileName(base: "stripe-pricing", input: input, style: .byApp, template: "") == "google-chrome-stripe-pricing")
        #expect(Namer.fileName(base: "x", input: input, style: .template, template: "{app}/{name} {time}") == "google-chrome-x 09.05.00")
    }

    @Test func recognisesSystemScreenshots() {
        #expect(Namer.isSystemScreenshotName("Screenshot 2026-11-16 at 6.40.17 PM.png"))
        #expect(Namer.isSystemScreenshotName("Capture d’écran 2026-11-16 à 18.40.17.png"))
        #expect(!Namer.isSystemScreenshotName("screenshot.png"))
    }
}

@Suite struct SensitiveTests {
    @Test func findsSecrets() {
        let kinds = SensitiveDetector.matches(in: "mail jane@acme.io key sk_live_abcdefghijklmnop card 4242 4242 4242 4242")
            .map(\.kind)
        #expect(kinds.contains(.email))
        #expect(kinds.contains(.secret))
        #expect(kinds.contains(.card))
    }

    @Test func rejectsNonLuhnNumbers() {
        #expect(!SensitiveDetector.matches(in: "order 1234 5678 9012 3456").contains { $0.kind == .card })
    }
}

@Suite struct SearchTests {
    @Test func parsesDatesAndApps() {
        let query = SearchQuery.parse("invoice yesterday app:safari")
        #expect(query.terms == ["invoice"])
        #expect(query.app == "safari")
        #expect(query.dateRange != nil)
    }

    @Test func toleratesTypos() {
        #expect(Fuzzy.matches(term: "recieve", in: "We receive payments"))
        #expect(!Fuzzy.matches(term: "pricing", in: "nothing relevant here"))
    }

    @Test func storeFindsTextAndTypos() async throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("glimpse-\(UUID().uuidString).sqlite")
        defer { try? FileManager.default.removeItem(at: url) }
        let store = try ShotStore(url: url)
        try await store.insert(ShotDraft(
            path: "/tmp/stripe-pricing.png", created: Date(), app: "Safari", bundleID: nil, windowTitle: "Pricing",
            host: "stripe.com", width: 10, height: 10, text: "Simple transparent pricing for everyone",
            boxes: .empty, hash: 1, source: .capture
        ))
        try await store.insert(ShotDraft(
            path: "/tmp/terminal.png", created: Date(), app: "Terminal", bundleID: nil, windowTitle: nil,
            host: nil, width: 10, height: 10, text: "error: cannot find module", boxes: .empty, hash: 2, source: .capture
        ))
        #expect(try await store.search(.parse("transparent")).map(\.name) == ["stripe-pricing"])
        #expect(try await store.search(.parse("transparnet")).map(\.name) == ["stripe-pricing"])
        #expect(try await store.search(.parse("app:terminal")).map(\.name) == ["terminal"])
        let terminal = try #require(try await store.shot(path: "/tmp/terminal.png"))
        try await store.move(id: terminal.id, to: "/tmp/module-error.png")
        #expect(try await store.search(.parse("module-error")).count == 1)
    }
}

@Suite struct StitcherTests {
    @Test func stitchesScrolledFrames() throws {
        let page = Self.page(width: 200, height: 1200)
        let stitcher = ScrollStitcher()
        for offset in stride(from: 0, through: 600, by: 150) {
            stitcher.add(page.cropping(to: CGRect(x: 0, y: offset, width: 200, height: 400))!)
        }
        #expect(stitcher.totalHeight == 1000)
    }

    static func page(width: Int, height: Int) -> CGImage {
        let context = CGContext(
            data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        )!
        var generator = SystemRandomNumberGenerator()
        for row in stride(from: 0, to: height, by: 6) {
            context.setFillColor(gray: CGFloat.random(in: 0...1, using: &generator), alpha: 1)
            context.fill(CGRect(x: 0, y: row, width: Int.random(in: 40...width, using: &generator), height: 6))
        }
        return context.makeImage()!
    }
}

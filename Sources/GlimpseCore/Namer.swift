import CoreGraphics
import Foundation

public enum NamingStyle: String, CaseIterable, Sendable, Identifiable {
    case clean
    case dated
    case byApp
    case template

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .clean: "Clean"
        case .dated: "Dated"
        case .byApp: "By app"
        case .template: "Custom"
        }
    }
}

public struct NamingInput: Sendable {
    public var lines: [TextBox]
    public var app: String?
    public var windowTitle: String?
    public var date: Date

    public init(lines: [TextBox], app: String?, windowTitle: String?, date: Date) {
        self.lines = lines
        self.app = app
        self.windowTitle = windowTitle
        self.date = date
    }
}

public enum Namer {
    public static let defaultTemplate = "{date} {name}"

    private static let browserNames: Set<String> = [
        "google chrome", "chrome", "safari", "firefox", "mozilla firefox", "arc", "brave", "brave browser",
        "microsoft edge", "edge", "dia", "opera", "vivaldi", "orion", "zen", "zen browser", "chromium",
    ]

    private static let genericTitles: Set<String> = [
        "", "untitled", "new tab", "nouvel onglet", "start page", "favorites", "home", "inbox",
        "desktop", "bureau", "finder", "window", "document",
    ]

    private static let stopWords: Set<String> = [
        "the", "a", "an", "and", "or", "of", "to", "in", "on", "for", "with", "by", "at", "from", "is", "are",
        "be", "this", "that", "your", "you", "my", "our", "it", "its", "as", "via", "how", "what", "why",
        "le", "la", "les", "un", "une", "des", "du", "de", "et", "ou", "en", "au", "aux", "pour", "par", "sur",
        "dans", "avec", "ce", "ces", "cette", "est", "sont", "vos", "votre", "nos", "notre", "mon", "ma", "mes",
        "der", "die", "das", "und", "el", "los", "las", "y",
    ]

    private static let menuWords: Set<String> = [
        "file", "edit", "view", "window", "help", "history", "bookmarks", "go", "format", "tools", "insert",
        "fichier", "édition", "edition", "présentation", "affichage", "fenêtre", "aide", "historique", "signets",
    ]

    private static let hostPattern = try! NSRegularExpression(
        pattern: #"(?<![@\w.-])((?:[a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])?\.)+(?:com|org|net|io|app|dev|ai|co|fr|de|uk|us|me|so|sh|tv|gg|xyz|info|edu|gov|ly|to|cc|ca|eu|ch|be|es|it|nl|jp|so|site|page|cloud|tech|design))(?![\w-])"#,
        options: [.caseInsensitive]
    )

    public static func host(in input: NamingInput) -> String? {
        if let title = input.windowTitle, let host = firstHost(in: title) { return host }
        let topLines = input.lines.filter { $0.rect.minY < 0.2 }
        for line in topLines {
            if let host = firstHost(in: line.text) { return host }
        }
        return nil
    }

    static func firstHost(in text: String) -> String? {
        let range = NSRange(text.startIndex..., in: text)
        guard let match = hostPattern.firstMatch(in: text, range: range),
              let hostRange = Range(match.range(at: 1), in: text)
        else { return nil }
        return text[hostRange].lowercased()
    }

    public static func siteLabel(_ host: String) -> String {
        var parts = host.split(separator: ".").map(String.init)
        guard parts.count >= 2 else { return host }
        parts.removeLast()
        if let last = parts.last, ["co", "com", "org", "net", "gov", "ac"].contains(last), parts.count >= 2 {
            parts.removeLast()
        }
        return parts.last ?? host
    }

    public static func cleanTitle(_ title: String?, app: String?) -> String? {
        guard let title else { return nil }
        let appName = app?.lowercased()
        let separators = [" — ", " – ", " - ", " | ", " · ", " • "]
        var segments = [title]
        for separator in separators {
            segments = segments.flatMap { $0.components(separatedBy: separator) }
        }
        let kept = segments
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { segment in
                let lower = segment.lowercased()
                if lower == appName || browserNames.contains(lower) || genericTitles.contains(lower) { return false }
                if lower.hasSuffix("profile") || lower.hasPrefix("profile ") { return false }
                if firstHost(in: lower) == lower { return false }
                return true
            }
        guard let first = kept.first, first.count >= 3 else { return nil }
        return first
    }

    public static func headline(in lines: [TextBox]) -> String? {
        let candidates = lines.filter { line in
            guard line.rect.minY < 0.7 else { return false }
            let words = line.text.split(whereSeparator: \.isWhitespace)
            guard (1...12).contains(words.count), line.text.filter(\.isLetter).count >= 4 else { return false }
            let menuHits = words.filter { menuWords.contains($0.lowercased()) }.count
            if menuHits >= 2 { return false }
            if firstHost(in: line.text) != nil, words.count == 1 { return false }
            return true
        }
        let best = candidates.max { a, b in
            let scoreA = a.rect.height * (1.15 - a.rect.minY * 0.3)
            let scoreB = b.rect.height * (1.15 - b.rect.minY * 0.3)
            return scoreA < scoreB
        }
        return best?.text
    }

    public static func significantWords(_ text: String, limit: Int) -> [String] {
        var words: [String] = []
        let tokens = text.lowercased().split { !($0.isLetter || $0.isNumber || $0 == "'" || $0 == "’") }
        for token in tokens {
            let word = String(token).trimmingCharacters(in: CharacterSet(charactersIn: "'’"))
            guard !word.isEmpty, !stopWords.contains(word), !words.contains(word) else { continue }
            if word.allSatisfy(\.isNumber), word.count > 4 { continue }
            words.append(word)
            if words.count == limit { break }
        }
        return words
    }

    public static func baseName(_ input: NamingInput) -> String {
        let host = host(in: input)
        let site = host.map(siteLabel)
        let subject = cleanTitle(input.windowTitle, app: input.app) ?? headline(in: input.lines)
        var words: [String] = []
        if let site { words.append(site) }
        if let subject {
            for word in significantWords(subject, limit: 5) where !words.contains(word) && word != site {
                words.append(word)
                if words.count >= 5 { break }
            }
        }
        if words.count <= (site == nil ? 0 : 1), let app = input.app {
            let appWord = slug(app)
            if !appWord.isEmpty, !words.contains(appWord) { words.insert(appWord, at: 0) }
        }
        let result = slug(words.joined(separator: " "))
        return result.isEmpty ? "screenshot" : result
    }

    public static func fileName(base: String, input: NamingInput, style: NamingStyle, template: String) -> String {
        let date = dateString(input.date)
        switch style {
        case .clean:
            return base
        case .dated:
            return "\(date)-\(base)"
        case .byApp:
            guard let app = input.app.map({ slug($0) }), !app.isEmpty, !base.hasPrefix(app) else { return base }
            return "\(app)-\(base)"
        case .template:
            let filled = template
                .replacingOccurrences(of: "{name}", with: base)
                .replacingOccurrences(of: "{app}", with: input.app.map({ slug($0) }) ?? "")
                .replacingOccurrences(of: "{date}", with: date)
                .replacingOccurrences(of: "{time}", with: timeString(input.date))
            let safe = filled
                .replacingOccurrences(of: "/", with: "-")
                .replacingOccurrences(of: ":", with: ".")
                .trimmingCharacters(in: .whitespacesAndNewlines)
            return safe.isEmpty ? base : safe
        }
    }

    public static func slug(_ text: String, maxLength: Int = 64) -> String {
        let stripped = text.applyingTransform(.stripDiacritics, reverse: false) ?? text
        var result = ""
        var pendingDash = false
        for character in stripped.lowercased() {
            if character.isLetter || character.isNumber {
                if pendingDash, !result.isEmpty { result.append("-") }
                pendingDash = false
                result.append(character)
            } else {
                pendingDash = true
            }
        }
        guard result.count > maxLength else { return result }
        var trimmed = String(result.prefix(maxLength))
        if let lastDash = trimmed.lastIndex(of: "-"), trimmed.distance(from: trimmed.startIndex, to: lastDash) > maxLength / 2 {
            trimmed = String(trimmed[..<lastDash])
        }
        return trimmed
    }

    public static func dateString(_ date: Date) -> String {
        let components = Calendar.current.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", components.year ?? 0, components.month ?? 0, components.day ?? 0)
    }

    public static func timeString(_ date: Date) -> String {
        let components = Calendar.current.dateComponents([.hour, .minute, .second], from: date)
        return String(format: "%02d.%02d.%02d", components.hour ?? 0, components.minute ?? 0, components.second ?? 0)
    }

    public static func isSystemScreenshotName(_ name: String) -> Bool {
        let range = NSRange(name.startIndex..., in: name)
        return systemScreenshotPattern.firstMatch(in: name, range: range) != nil
    }

    private static let systemScreenshotPattern = try! NSRegularExpression(
        pattern: #"^(Screenshot|Screen Shot|Capture d[’']écran|Capture d[’']ecran|Bildschirmfoto|Captura de pantalla|Schermata|Skärmavbild|Schermafbeelding|CleanShot|Shottr|SCR-)[\s_-]*\d"#,
        options: [.caseInsensitive]
    )
}

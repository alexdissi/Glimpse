import Foundation

public struct BugReport: Sendable, Equatable {
    public var title: String
    public var body: String

    public init(title: String, body: String) {
        self.title = title
        self.body = body
    }
}

public enum BugReportBuilder {
    private static let errorPattern = try! NSRegularExpression(
        pattern: #"(error|exception|failed|failure|fatal|panic|undefined|cannot|can't|couldn't|unable|refused|denied|timed? ?out|traceback|crash|not found|invalid|unexpected|erreur|échec|impossible|\b[45]\d\d\b)"#,
        options: [.caseInsensitive]
    )

    public static func errorLines(in lines: [String]) -> [String] {
        lines.filter { line in
            errorPattern.firstMatch(in: line, range: NSRange(line.startIndex..., in: line)) != nil
        }
    }

    public static func build(
        lines: [String], app: String?, host: String?, windowTitle: String?, created: Date, system: String,
        summary: String? = nil, suggestedTitle: String? = nil
    ) -> BugReport {
        let errors = Array(errorLines(in: lines).prefix(12))
        let headline = suggestedTitle
            ?? errors.first.map { String($0.prefix(90)) }
            ?? windowTitle.map { "Problem in \($0)" }
            ?? "Problem in \(app ?? "the app")"

        var body = "## What happened\n\n"
        body += summary ?? "Screenshot of \(app ?? "the app")\(host.map { " on \($0)" } ?? "") showing a problem."
        body += "\n\n"
        if !errors.isEmpty {
            body += "## Error\n\n```\n" + errors.joined(separator: "\n") + "\n```\n\n"
        }
        body += "## Context\n\n"
        if let app { body += "- App: \(app)\n" }
        if let host { body += "- Site: \(host)\n" }
        if let windowTitle, !windowTitle.isEmpty { body += "- Window: \(windowTitle)\n" }
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime]
        body += "- Captured: \(formatter.string(from: created))\n"
        body += "- System: \(system)\n\n"
        body += "## Screenshot\n\n_Pasted below._\n"
        return BugReport(title: headline, body: body)
    }

    public static func githubURL(repository: String, report: BugReport) -> URL? {
        let trimmed = repository
            .replacingOccurrences(of: "https://github.com/", with: "")
            .trimmingCharacters(in: CharacterSet(charactersIn: "/ "))
        guard trimmed.split(separator: "/").count == 2 else { return nil }
        var components = URLComponents(string: "https://github.com/\(trimmed)/issues/new")
        components?.queryItems = [
            URLQueryItem(name: "title", value: report.title),
            URLQueryItem(name: "body", value: report.body),
        ]
        return components?.url
    }

    public static func linearURL(report: BugReport) -> URL? {
        var components = URLComponents(string: "https://linear.app/new")
        components?.queryItems = [
            URLQueryItem(name: "title", value: report.title),
            URLQueryItem(name: "description", value: report.body),
        ]
        return components?.url
    }

    public static func slackText(report: BugReport) -> String {
        let body = report.body
            .replacingOccurrences(of: "## ", with: "*")
            .components(separatedBy: "\n")
            .map { $0.hasPrefix("*") && !$0.hasPrefix("**") ? $0 + "*" : $0 }
            .joined(separator: "\n")
        return "*\(report.title)*\n\n\(body)"
    }
}

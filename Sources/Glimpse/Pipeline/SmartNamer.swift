import Foundation
import FoundationModels
import GlimpseCore

enum SmartNamer {
    static var isAvailable: Bool {
        SystemLanguageModel.default.isAvailable
    }

    static func name(app: String?, title: String?, host: String?, text: String) async -> String? {
        guard isAvailable else { return nil }
        let session = LanguageModelSession(
            instructions: """
            You name screenshot files. Reply with 2 to 5 lowercase words that say precisely what the screenshot shows: \
            the product, website, page, document or topic. Use the main language of the text on screen. \
            Reply with the words only: no punctuation, no quotes, no file extension, no explanation.
            """
        )
        let prompt = """
        App: \(app ?? "unknown")
        Window title: \(title ?? "none")
        Website: \(host ?? "none")
        Text on screen:
        \(text.prefix(1400))
        """
        do {
            let response = try await session.respond(to: prompt, options: GenerationOptions(temperature: 0.2))
            let firstLine = response.content.split(whereSeparator: \.isNewline).first.map(String.init) ?? ""
            let words = firstLine.split(whereSeparator: \.isWhitespace)
            guard (1...7).contains(words.count) else { return nil }
            let slug = Namer.slug(firstLine)
            return slug.count >= 3 ? slug : nil
        } catch {
            return nil
        }
    }

    static func describeProblem(app: String?, errors: [String], text: String) async -> (title: String, summary: String)? {
        guard isAvailable else { return nil }
        let session = LanguageModelSession(
            instructions: """
            You write bug report titles and summaries from the text of a screenshot. \
            Reply in exactly two lines. Line 1: a short, specific title under 80 characters. \
            Line 2: one or two plain sentences that say what went wrong. No markdown, no labels.
            """
        )
        let prompt = """
        App: \(app ?? "unknown")
        Error lines: \(errors.prefix(8).joined(separator: " | "))
        Screen text:
        \(text.prefix(1500))
        """
        do {
            let response = try await session.respond(to: prompt, options: GenerationOptions(temperature: 0.3))
            let lines = response.content.split(whereSeparator: \.isNewline).map {
                $0.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: "Title: ", with: "")
                    .replacingOccurrences(of: "Summary: ", with: "")
            }.filter { !$0.isEmpty }
            guard lines.count >= 2 else { return nil }
            return (String(lines[0].prefix(100)), lines[1...].joined(separator: " "))
        } catch {
            return nil
        }
    }
}

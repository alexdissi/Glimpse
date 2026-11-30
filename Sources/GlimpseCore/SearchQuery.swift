import Foundation

public struct SearchQuery: Sendable, Equatable {
    public var raw: String
    public var terms: [String]
    public var dateRange: Range<Date>?
    public var dateLabel: String?
    public var app: String?
    public var source: ShotSource?

    public init(
        raw: String = "", terms: [String] = [], dateRange: Range<Date>? = nil, dateLabel: String? = nil,
        app: String? = nil, source: ShotSource? = nil
    ) {
        self.raw = raw
        self.terms = terms
        self.dateRange = dateRange
        self.dateLabel = dateLabel
        self.app = app
        self.source = source
    }

    public var hasText: Bool { !terms.isEmpty }
    public var isEmpty: Bool { terms.isEmpty && dateRange == nil && app == nil && source == nil }

    private enum Period {
        case today, yesterday, thisWeek, lastWeek, thisMonth, lastMonth
    }

    private static let phrases: [(String, Period)] = [
        ("last week", .lastWeek), ("semaine dernière", .lastWeek), ("semaine derniere", .lastWeek),
        ("this week", .thisWeek), ("cette semaine", .thisWeek),
        ("last month", .lastMonth), ("mois dernier", .lastMonth),
        ("this month", .thisMonth), ("ce mois", .thisMonth),
        ("yesterday", .yesterday), ("hier", .yesterday),
        ("today", .today), ("aujourd'hui", .today), ("aujourd’hui", .today),
    ]

    public static func parse(_ text: String, now: Date = Date(), calendar: Calendar = .current) -> SearchQuery {
        var query = SearchQuery(raw: text)
        var remaining = " " + text.lowercased() + " "

        for (phrase, period) in phrases {
            guard let range = remaining.range(of: " \(phrase) ") else { continue }
            remaining.replaceSubrange(range, with: " ")
            query.dateRange = Self.range(for: period, now: now, calendar: calendar)
            query.dateLabel = phrase
            break
        }

        var terms: [String] = []
        for token in remaining.split(whereSeparator: \.isWhitespace) {
            let word = String(token)
            if word.hasPrefix("app:"), word.count > 4 {
                query.app = String(word.dropFirst(4))
                continue
            }
            let trimmed = word.trimmingCharacters(in: CharacterSet.punctuationCharacters.subtracting(CharacterSet(charactersIn: "#@$_-")))
            if !trimmed.isEmpty { terms.append(trimmed) }
        }
        query.terms = terms
        return query
    }

    private static func range(for period: Period, now: Date, calendar: Calendar) -> Range<Date> {
        let startOfToday = calendar.startOfDay(for: now)
        func add(_ component: Calendar.Component, _ value: Int, to date: Date) -> Date {
            calendar.date(byAdding: component, value: value, to: date) ?? date
        }
        switch period {
        case .today:
            return startOfToday..<add(.day, 1, to: startOfToday)
        case .yesterday:
            return add(.day, -1, to: startOfToday)..<startOfToday
        case .thisWeek:
            let start = calendar.dateInterval(of: .weekOfYear, for: now)?.start ?? startOfToday
            return start..<add(.day, 7, to: start)
        case .lastWeek:
            let thisWeek = calendar.dateInterval(of: .weekOfYear, for: now)?.start ?? startOfToday
            return add(.day, -7, to: thisWeek)..<thisWeek
        case .thisMonth:
            let start = calendar.dateInterval(of: .month, for: now)?.start ?? startOfToday
            return start..<add(.month, 1, to: start)
        case .lastMonth:
            let thisMonth = calendar.dateInterval(of: .month, for: now)?.start ?? startOfToday
            return add(.month, -1, to: thisMonth)..<thisMonth
        }
    }
}

public enum Fuzzy {
    public static func distance(_ a: String, _ b: String, limit: Int) -> Int {
        let left = Array(a), right = Array(b)
        if abs(left.count - right.count) > limit { return limit + 1 }
        if left.isEmpty { return right.count }
        if right.isEmpty { return left.count }
        var beforePrevious = [Int](repeating: 0, count: right.count + 1)
        var previous = Array(0...right.count)
        var current = [Int](repeating: 0, count: right.count + 1)
        for i in 1...left.count {
            current[0] = i
            var rowMinimum = current[0]
            for j in 1...right.count {
                let cost = left[i - 1] == right[j - 1] ? 0 : 1
                var value = min(previous[j] + 1, current[j - 1] + 1, previous[j - 1] + cost)
                if i > 1, j > 1, left[i - 1] == right[j - 2], left[i - 2] == right[j - 1] {
                    value = min(value, beforePrevious[j - 2] + 1)
                }
                current[j] = value
                rowMinimum = min(rowMinimum, value)
            }
            if rowMinimum > limit { return limit + 1 }
            (beforePrevious, previous, current) = (previous, current, beforePrevious)
        }
        return previous[right.count]
    }

    public static func tolerance(for term: String) -> Int {
        term.count >= 8 ? 2 : (term.count >= 4 ? 1 : 0)
    }

    public static func matches(term: String, in text: String) -> Bool {
        let needle = fold(term)
        let haystack = fold(text)
        if haystack.contains(needle) { return true }
        let limit = tolerance(for: needle)
        guard limit > 0 else { return false }
        for word in haystack.split(whereSeparator: { !$0.isLetter && !$0.isNumber }) {
            if distance(String(word), needle, limit: limit) <= limit { return true }
            if word.count > needle.count, distance(String(word.prefix(needle.count)), needle, limit: limit) <= limit {
                return true
            }
        }
        return false
    }

    public static func fold(_ text: String) -> String {
        text.folding(options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive], locale: nil)
    }

    public static func trigrams(_ term: String) -> [String] {
        let characters = Array(fold(term))
        guard characters.count >= 3 else { return [] }
        return (0...(characters.count - 3)).map { String(characters[$0..<($0 + 3)]) }
    }
}

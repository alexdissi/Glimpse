import Foundation

public enum SensitiveKind: String, Sendable, CaseIterable {
    case email
    case card
    case secret
    case iban
    case phone

    public var title: String {
        switch self {
        case .email: "Email addresses"
        case .card: "Card numbers"
        case .secret: "API keys and tokens"
        case .iban: "Bank account numbers"
        case .phone: "Phone numbers"
        }
    }
}

public enum SensitiveDetector {
    private static let sources: [(SensitiveKind, String)] = [
        (.email, #"[A-Z0-9._%+-]+@[A-Z0-9.-]+\.[A-Z]{2,}"#),
        (.secret, #"\b(?:sk|pk|rk)_(?:live|test)_[A-Za-z0-9]{8,}"#),
        (.secret, #"\bsk-(?:proj-|ant-)?[A-Za-z0-9_-]{16,}"#),
        (.secret, #"\bgh[pousr]_[A-Za-z0-9]{20,}"#),
        (.secret, #"\bgithub_pat_[A-Za-z0-9_]{20,}"#),
        (.secret, #"\bAKIA[0-9A-Z]{16}\b"#),
        (.secret, #"\bxox[abprs]-[A-Za-z0-9-]{10,}"#),
        (.secret, #"\bAIza[0-9A-Za-z_-]{30,}"#),
        (.secret, #"\beyJ[A-Za-z0-9_-]{8,}\.[A-Za-z0-9_-]{8,}\.[A-Za-z0-9_-]{4,}"#),
        (.secret, #"\b(?=[A-Za-z0-9_\-]*\d)(?=[A-Za-z0-9_\-]*[A-Za-z])[A-Za-z0-9_\-]{32,}\b"#),
        (.iban, #"\b[A-Z]{2}\d{2}(?: ?[A-Z0-9]{4}){3,7}(?: ?[A-Z0-9]{1,3})?\b"#),
        (.card, #"\b(?:\d[ -]?){12,18}\d\b"#),
        (.phone, #"(?<![\w.])\+\d{1,3}[ .-]?\(?\d{1,4}\)?(?:[ .-]?\d{2,4}){2,4}\b"#),
    ]

    private static let patterns: [(SensitiveKind, NSRegularExpression)] = sources.map { kind, pattern in
        (kind, try! NSRegularExpression(pattern: pattern, options: kind == .email ? [.caseInsensitive] : []))
    }

    public static func matches(in text: String) -> [(kind: SensitiveKind, range: Range<String.Index>)] {
        let fullRange = NSRange(text.startIndex..., in: text)
        var found: [(kind: SensitiveKind, range: Range<String.Index>)] = []
        for (kind, regex) in patterns {
            for match in regex.matches(in: text, range: fullRange) {
                guard let range = Range(match.range, in: text) else { continue }
                if found.contains(where: { $0.range.overlaps(range) }) { continue }
                if kind == .card, !passesLuhn(String(text[range])) { continue }
                found.append((kind, range))
            }
        }
        return found
    }

    public static func ranges(in text: String) -> [Range<String.Index>] {
        matches(in: text).map(\.range)
    }

    static func passesLuhn(_ candidate: String) -> Bool {
        let digits = candidate.compactMap(\.wholeNumberValue)
        guard (13...19).contains(digits.count) else { return false }
        var sum = 0
        for (index, digit) in digits.reversed().enumerated() {
            if index % 2 == 1 {
                let doubled = digit * 2
                sum += doubled > 9 ? doubled - 9 : doubled
            } else {
                sum += digit
            }
        }
        return sum % 10 == 0
    }
}

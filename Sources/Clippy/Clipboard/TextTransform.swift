import Foundation

/// Ways to change text as you paste it: ⌘T in the popup, or right-click →
/// Paste As. The item in history stays as it was.
enum TextTransform: String, CaseIterable, Identifiable {
    // Case
    case uppercase, lowercase, titleCase, sentenceCase
    // Clean up
    case trimWhitespace, joinLines, removeExtraBlankLines
    // Developer
    case prettyJSON, compactJSON, urlEncode, urlDecode, base64Encode, base64Decode, camelCase, snakeCase
    // Extract
    case extractLinks, extractEmails

    var id: String { rawValue }

    enum Category: String, CaseIterable, Identifiable {
        case caseChange, cleanUp, developer, extract
        var id: String { rawValue }

        var title: String {
            switch self {
            case .caseChange: return "Case"
            case .cleanUp: return "Clean Up"
            case .developer: return "Developer"
            case .extract: return "Extract"
            }
        }

        var transforms: [TextTransform] { TextTransform.allCases.filter { $0.category == self } }
    }

    var category: Category {
        switch self {
        case .uppercase, .lowercase, .titleCase, .sentenceCase: return .caseChange
        case .trimWhitespace, .joinLines, .removeExtraBlankLines: return .cleanUp
        case .prettyJSON, .compactJSON, .urlEncode, .urlDecode, .base64Encode, .base64Decode, .camelCase, .snakeCase:
            return .developer
        case .extractLinks, .extractEmails: return .extract
        }
    }

    var title: String {
        switch self {
        case .uppercase: return "UPPERCASE"
        case .lowercase: return "lowercase"
        case .titleCase: return "Title Case"
        case .sentenceCase: return "Sentence case"
        case .trimWhitespace: return "Trim Spaces"
        case .joinLines: return "Join Lines"
        case .removeExtraBlankLines: return "Remove Extra Blank Lines"
        case .prettyJSON: return "Pretty JSON"
        case .compactJSON: return "Compact JSON"
        case .urlEncode: return "URL Encode"
        case .urlDecode: return "URL Decode"
        case .base64Encode: return "Base64 Encode"
        case .base64Decode: return "Base64 Decode"
        case .camelCase: return "camelCase"
        case .snakeCase: return "snake_case"
        case .extractLinks: return "Links Only"
        case .extractEmails: return "Email Addresses Only"
        }
    }

    /// The changed text, or nil when this transform doesn't fit the text
    /// (not JSON, not Base64, no links found...).
    func apply(_ text: String) -> String? {
        let out: String?
        switch self {
        case .uppercase: out = text.uppercased()
        case .lowercase: out = text.lowercased()
        case .titleCase: out = Self.titleCase(text)
        case .sentenceCase: out = Self.sentenceCase(text)
        case .trimWhitespace: out = Self.trim(text)
        case .joinLines: out = Self.joinLines(text)
        case .removeExtraBlankLines: out = Self.removeExtraBlankLines(text)
        case .prettyJSON: out = Self.json(text, pretty: true)
        case .compactJSON: out = Self.json(text, pretty: false)
        case .urlEncode: out = text.addingPercentEncoding(withAllowedCharacters: Self.urlAllowed)
        case .urlDecode: out = text.replacingOccurrences(of: "+", with: " ").removingPercentEncoding
        case .base64Encode: out = Data(text.utf8).base64EncodedString()
        case .base64Decode: out = Self.base64Decode(text)
        case .camelCase: out = Self.camelCase(text)
        case .snakeCase: out = Self.snakeCase(text)
        case .extractLinks: out = Self.extract(text, types: .link)
        case .extractEmails: out = Self.extractEmails(text)
        }
        guard let out, !out.isEmpty else { return nil }
        return out
    }

    // MARK: Counts

    struct Counts: Equatable {
        let words: Int
        let characters: Int
        let lines: Int

        var summary: String {
            func n(_ v: Int, _ one: String) -> String { "\(v.formatted()) \(one)\(v == 1 ? "" : "s")" }
            return [n(words, "word"), n(characters, "character"), n(lines, "line")].joined(separator: " · ")
        }
    }

    static func counts(_ text: String) -> Counts {
        var words = 0
        text.enumerateSubstrings(in: text.startIndex..., options: [.byWords, .substringNotRequired]) { _, _, _, _ in
            words += 1
        }
        let lines = text.isEmpty ? 0 : text.components(separatedBy: .newlines).count
        return Counts(words: words, characters: text.count, lines: lines)
    }

    // MARK: Helpers

    /// RFC 3986 unreserved characters; everything else is percent-encoded.
    private static let urlAllowed = CharacterSet(
        charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~"
    )

    private static func trim(_ text: String) -> String {
        text.components(separatedBy: "\n")
            .map { line -> String in
                var s = Substring(line)
                while let last = s.last, last == " " || last == "\t" || last == "\r" { s = s.dropLast() }
                return String(s)
            }
            .joined(separator: "\n")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func joinLines(_ text: String) -> String {
        text.components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
            .joined(separator: " ")
    }

    private static func removeExtraBlankLines(_ text: String) -> String {
        var out: [String] = []
        var lastBlank = false
        for line in text.components(separatedBy: .newlines) {
            let blank = line.trimmingCharacters(in: .whitespaces).isEmpty
            if blank && (lastBlank || out.isEmpty) { continue }
            out.append(blank ? "" : line)
            lastBlank = blank
        }
        while out.last == "" { out.removeLast() }
        return out.joined(separator: "\n")
    }

    private static func titleCase(_ text: String) -> String {
        let small: Set<String> = ["a", "an", "and", "as", "at", "but", "by", "for", "in", "of", "on", "or", "the", "to", "vs", "via"]
        var result = ""
        var wordIndex = 0
        var lastEnd = text.startIndex
        text.enumerateSubstrings(in: text.startIndex..., options: .byWords) { word, range, _, _ in
            guard let word else { return }
            result += text[lastEnd..<range.lowerBound]
            let lower = word.lowercased()
            let afterBreak = wordIndex == 0 || text[lastEnd..<range.lowerBound].contains { ":.!?\n".contains($0) }
            if !afterBreak && small.contains(lower) {
                result += lower
            } else if word.dropFirst().contains(where: \.isUppercase) {
                result += word // Keep iPhone, macOS, NASA as written.
            } else {
                result += lower.prefix(1).uppercased() + lower.dropFirst()
            }
            wordIndex += 1
            lastEnd = range.upperBound
        }
        result += text[lastEnd...]
        return result
    }

    private static func sentenceCase(_ text: String) -> String {
        var result = ""
        var capitalizeNext = true
        for ch in text.lowercased() {
            if capitalizeNext, ch.isLetter {
                result += String(ch).uppercased()
                capitalizeNext = false
            } else {
                result.append(ch)
            }
            if ".!?\n".contains(ch) { capitalizeNext = true }
        }
        // A lone "i" is always a capital.
        return result.replacingOccurrences(of: #"\bi\b"#, with: "I", options: .regularExpression)
    }

    private static func json(_ text: String, pretty: Bool) -> String? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let data = trimmed.data(using: .utf8),
              let object = try? JSONSerialization.jsonObject(with: data, options: [.fragmentsAllowed]),
              object is [Any] || object is [String: Any] else { return nil }
        var options: JSONSerialization.WritingOptions = [.withoutEscapingSlashes]
        if pretty { options.formUnion([.prettyPrinted, .sortedKeys]) }
        guard let out = try? JSONSerialization.data(withJSONObject: object, options: options) else { return nil }
        return String(decoding: out, as: UTF8.self)
    }

    private static func base64Decode(_ text: String) -> String? {
        var s = text.filter { !$0.isWhitespace }
            .replacingOccurrences(of: "-", with: "+")
            .replacingOccurrences(of: "_", with: "/")
        guard !s.isEmpty else { return nil }
        while s.count % 4 != 0 { s += "=" }
        guard let data = Data(base64Encoded: s), let string = String(data: data, encoding: .utf8) else { return nil }
        return string
    }

    /// Splits "someValue", "some_value", "Some value" and "some-value" into words.
    static func words(_ text: String) -> [String] {
        var words: [String] = []
        var current = ""
        var previous: Character?
        for ch in text {
            if ch.isLetter || ch.isNumber {
                if let p = previous, ch.isUppercase, p.isLowercase || p.isNumber, !current.isEmpty {
                    words.append(current)
                    current = ""
                }
                current.append(ch)
            } else if !current.isEmpty {
                words.append(current)
                current = ""
            }
            previous = ch
        }
        if !current.isEmpty { words.append(current) }
        return words
    }

    private static func camelCase(_ text: String) -> String {
        let parts = words(text).map { $0.lowercased() }
        guard let first = parts.first else { return "" }
        return first + parts.dropFirst().map { $0.prefix(1).uppercased() + $0.dropFirst() }.joined()
    }

    private static func snakeCase(_ text: String) -> String {
        words(text).map { $0.lowercased() }.joined(separator: "_")
    }

    private static func extract(_ text: String, types: NSTextCheckingResult.CheckingType) -> String? {
        guard let detector = try? NSDataDetector(types: types.rawValue) else { return nil }
        var seen = Set<String>()
        let found = detector.matches(in: text, range: NSRange(text.startIndex..., in: text)).compactMap { match -> String? in
            guard let url = match.url, url.scheme != "mailto" else { return nil }
            let s = Range(match.range, in: text).map { String(text[$0]) } ?? url.absoluteString
            return seen.insert(s).inserted ? s : nil
        }
        return found.isEmpty ? nil : found.joined(separator: "\n")
    }

    private static func extractEmails(_ text: String) -> String? {
        let pattern = #"[A-Za-z0-9._%+\-]+@[A-Za-z0-9.\-]+\.[A-Za-z]{2,}"#
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return nil }
        var seen = Set<String>()
        let found = regex.matches(in: text, range: NSRange(text.startIndex..., in: text)).compactMap { m -> String? in
            guard let r = Range(m.range, in: text) else { return nil }
            let s = String(text[r])
            return seen.insert(s.lowercased()).inserted ? s : nil
        }
        return found.isEmpty ? nil : found.joined(separator: "\n")
    }
}

extension ClipItem {
    /// The text transforms work on: text, rich text, links and colours.
    var transformableText: String? {
        guard [.text, .richText, .link, .color].contains(kind),
              let text = plainText, !text.isEmpty else { return nil }
        return text
    }
}

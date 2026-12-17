import Foundation

/// The search field, read as words plus a few filters:
///   app:Safari  app:"Google Chrome"   items copied in that app
///   today  yesterday  week  month      when it was copied
/// Everything else is matched against the item's text.
struct SearchQuery: Equatable {
    var text: String = ""
    var app: String?
    var period: Period?

    enum Period: String, CaseIterable {
        case today, yesterday, week, month

        var title: String {
            switch self {
            case .today: return "Today"
            case .yesterday: return "Yesterday"
            case .week: return "Last 7 days"
            case .month: return "Last 30 days"
            }
        }

        func contains(_ date: Date, now: Date, calendar: Calendar = .current) -> Bool {
            let startOfToday = calendar.startOfDay(for: now)
            switch self {
            case .today:
                return date >= startOfToday
            case .yesterday:
                guard let start = calendar.date(byAdding: .day, value: -1, to: startOfToday) else { return false }
                return date >= start && date < startOfToday
            case .week:
                return date >= now.addingTimeInterval(-7 * 86_400)
            case .month:
                return date >= now.addingTimeInterval(-30 * 86_400)
            }
        }
    }

    var isEmpty: Bool { text.isEmpty && app == nil && period == nil }

    init(text: String = "", app: String? = nil, period: Period? = nil) {
        self.text = text
        self.app = app
        self.period = period
    }

    init(parsing raw: String) {
        var words: [String] = []
        var i = raw.startIndex
        while i < raw.endIndex {
            if raw[i].isWhitespace { i = raw.index(after: i); continue }
            // One token, with "quoted parts" kept together.
            var token = ""
            var quoted = false
            while i < raw.endIndex, quoted || !raw[i].isWhitespace {
                if raw[i] == "\"" { quoted.toggle() } else { token.append(raw[i]) }
                i = raw.index(after: i)
            }
            let lower = token.lowercased()
            if lower.hasPrefix("app:") {
                let name = String(token.dropFirst(4)).trimmingCharacters(in: .whitespaces)
                if !name.isEmpty { app = name }
            } else if let p = Period(rawValue: lower), period == nil {
                period = p
            } else if !token.isEmpty {
                words.append(token)
            }
        }
        text = words.joined(separator: " ")
    }

    func matches(_ item: ClipItem, now: Date = Date()) -> Bool {
        if let app {
            guard let name = item.sourceName, name.localizedCaseInsensitiveContains(app) else { return false }
        }
        if let period, !period.contains(item.date, now: now) { return false }
        return item.matches(query: text)
    }

    /// The query with `app:` set to this app (replacing any other).
    static func setting(app name: String?, in raw: String) -> String {
        var parts = tokens(raw).filter { !$0.lowercased().hasPrefix("app:") }
        if let name { parts.insert(name.contains(" ") ? "app:\"\(name)\"" : "app:\(name)", at: 0) }
        return parts.joined(separator: " ") + (parts.isEmpty ? "" : " ")
    }

    /// The query with this period (replacing any other).
    static func setting(period: Period?, in raw: String) -> String {
        var parts = tokens(raw).filter { Period(rawValue: $0.lowercased()) == nil }
        if let period { parts.append(period.rawValue) }
        return parts.joined(separator: " ") + (parts.isEmpty ? "" : " ")
    }

    /// Splits on spaces but keeps app:"Two Words" in one piece.
    private static func tokens(_ raw: String) -> [String] {
        var out: [String] = []
        var current = ""
        var quoted = false
        for ch in raw {
            if ch == "\"" { quoted.toggle() }
            if ch.isWhitespace && !quoted {
                if !current.isEmpty { out.append(current); current = "" }
            } else {
                current.append(ch)
            }
        }
        if !current.isEmpty { out.append(current) }
        return out
    }
}

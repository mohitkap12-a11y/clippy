import AppKit

/// Things Clippy can do with what you copied: call a phone number, open an
/// address in Maps, add a date to Calendar, write to an email address or
/// track a parcel. Found on this Mac with NSDataDetector; nothing is sent.
struct SmartAction: Identifiable, Equatable {
    enum Kind: String {
        case call, faceTime, message, maps, calendar, email, track
    }

    struct EventDraft: Equatable {
        let title: String
        let start: Date
        let duration: TimeInterval
        let allDay: Bool
    }

    let kind: Kind
    let title: String
    let symbol: String
    var url: URL?
    var event: EventDraft?

    var id: String { kind.rawValue + title }

    func perform() {
        if let event {
            // A one-event .ics file opens Calendar's "add event" sheet; no
            // calendar permission is needed.
            if let file = CalendarEvent.file(event) { NSWorkspace.shared.open(file) }
        } else if let url {
            NSWorkspace.shared.open(url)
        }
    }
}

enum SmartActions {
    private static let cache = NSCache<NSString, Box>()
    private final class Box { let actions: [SmartAction]; init(_ a: [SmartAction]) { actions = a } }

    /// Actions for a text item, worked out once per item.
    static func actions(for item: ClipItem) -> [SmartAction] {
        guard item.kind == .text || item.kind == .richText, let text = item.plainText else { return [] }
        let key = item.id.uuidString as NSString
        if let hit = cache.object(forKey: key) { return hit.actions }
        let found = actions(in: text)
        cache.setObject(Box(found), forKey: key)
        return found
    }

    /// Up to one action per kind of thing found, in the order they appear.
    static func actions(in raw: String, now: Date = Date()) -> [SmartAction] {
        let text = String(raw.prefix(4_000))
        guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return [] }
        var out: [SmartAction] = []
        var seen = Set<SmartAction.Kind>()
        func add(_ a: SmartAction?) {
            guard let a, seen.insert(a.kind).inserted else { return }
            out.append(a)
        }

        let types: NSTextCheckingResult.CheckingType = [.phoneNumber, .address, .date, .link]
        if let detector = try? NSDataDetector(types: types.rawValue) {
            for m in detector.matches(in: text, range: NSRange(text.startIndex..., in: text)) {
                let snippet = Range(m.range, in: text).map { String(text[$0]) } ?? ""
                switch m.resultType {
                case .phoneNumber:
                    guard let number = m.phoneNumber else { continue }
                    let dial = number.filter { $0.isNumber || $0 == "+" }
                    guard dial.filter(\.isNumber).count >= 7 else { continue }
                    add(SmartAction(kind: .call, title: "Call \(number)", symbol: "phone",
                                    url: URL(string: "tel:\(dial)")!))
                    add(SmartAction(kind: .faceTime, title: "FaceTime \(number)", symbol: "video",
                                    url: URL(string: "facetime:\(dial)")!))
                    add(SmartAction(kind: .message, title: "Message \(number)", symbol: "message",
                                    url: URL(string: "sms:\(dial)")!))
                case .address:
                    let q = snippet.replacingOccurrences(of: "\n", with: ", ")
                    guard let enc = q.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed),
                          let url = URL(string: "maps://?q=\(enc)") else { continue }
                    add(SmartAction(kind: .maps, title: "Open in Maps", symbol: "map", url: url))
                case .date:
                    guard let date = m.date else { continue }
                    let allDay = isAllDay(snippet, date: date)
                    let draft = SmartAction.EventDraft(title: eventTitle(text, without: snippet), start: date,
                                                       duration: m.duration, allDay: allDay)
                    let f = DateFormatter()
                    f.dateStyle = .medium
                    f.timeStyle = allDay ? .none : .short
                    add(SmartAction(kind: .calendar, title: "Add to Calendar: \(f.string(from: date))",
                                    symbol: "calendar.badge.plus", event: draft))
                case .link:
                    guard let url = m.url, url.scheme == "mailto" else { continue }
                    let address = url.absoluteString.replacingOccurrences(of: "mailto:", with: "")
                    add(SmartAction(kind: .email, title: "New Email to \(address)", symbol: "envelope", url: url))
                default:
                    continue
                }
            }
        }
        if let track = trackingAction(text) { add(track) }
        return out
    }

    // MARK: Tracking numbers

    /// UPS (1Z…) and USPS (20–22 digits starting 9x) tracking numbers, when
    /// the copy is just the number.
    static func trackingAction(_ raw: String) -> SmartAction? {
        let t = raw.trimmingCharacters(in: .whitespacesAndNewlines).replacingOccurrences(of: " ", with: "").uppercased()
        if t.range(of: #"^1Z[0-9A-Z]{16}$"#, options: .regularExpression) != nil {
            return SmartAction(kind: .track, title: "Track UPS Package", symbol: "shippingbox",
                               url: URL(string: "https://www.ups.com/track?tracknum=\(t)")!)
        }
        if t.range(of: #"^9[1-5]\d{18,20}$"#, options: .regularExpression) != nil {
            return SmartAction(kind: .track, title: "Track USPS Package", symbol: "shippingbox",
                               url: URL(string: "https://tools.usps.com/go/TrackConfirmAction?tLabels=\(t)")!)
        }
        return nil
    }

    // MARK: Dates

    /// NSDataDetector sets noon when no time was written.
    private static func isAllDay(_ snippet: String, date: Date) -> Bool {
        let c = Calendar.current.dateComponents([.hour, .minute], from: date)
        guard c.hour == 12, c.minute == 0 else { return false }
        let s = snippet.lowercased()
        return !(s.contains("12") || s.contains("noon") || s.contains("pm") || s.contains("am"))
    }

    /// The first line of the copy, which usually names the event ("Team
    /// lunch on March 3 at 1:30"). The date stays in: macOS reads words like
    /// "lunch" as part of the date, so cutting it out loses the name.
    private static func eventTitle(_ text: String, without snippet: String) -> String {
        let firstLine = text.components(separatedBy: .newlines)
            .first { !$0.trimmingCharacters(in: .whitespaces).isEmpty } ?? ""
        let title = firstLine.trimmingCharacters(in: .whitespaces)
        return title.isEmpty ? "Event" : String(title.prefix(80))
    }
}

/// Writes a single-event calendar file to a temporary folder.
enum CalendarEvent {
    static func ics(title: String, start: Date, duration: TimeInterval, allDay: Bool, now: Date = Date()) -> String {
        let utc = DateFormatter()
        utc.locale = Locale(identifier: "en_US_POSIX")
        utc.timeZone = TimeZone(identifier: "UTC")
        utc.dateFormat = "yyyyMMdd'T'HHmmss'Z'"
        let day = DateFormatter()
        day.locale = Locale(identifier: "en_US_POSIX")
        day.dateFormat = "yyyyMMdd"

        let safeTitle = title
            .replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: ",", with: "\\,")
            .replacingOccurrences(of: ";", with: "\\;")
        var lines = [
            "BEGIN:VCALENDAR", "VERSION:2.0", "PRODID:-//Clippy//EN",
            "BEGIN:VEVENT",
            "UID:\(UUID().uuidString)@clippy",
            "DTSTAMP:\(utc.string(from: now))",
            "SUMMARY:\(safeTitle)",
        ]
        if allDay {
            let next = Calendar.current.date(byAdding: .day, value: 1, to: start) ?? start
            lines += ["DTSTART;VALUE=DATE:\(day.string(from: start))", "DTEND;VALUE=DATE:\(day.string(from: next))"]
        } else {
            let end = start.addingTimeInterval(duration > 0 ? duration : 3600)
            lines += ["DTSTART:\(utc.string(from: start))", "DTEND:\(utc.string(from: end))"]
        }
        lines += ["END:VEVENT", "END:VCALENDAR"]
        return lines.joined(separator: "\r\n") + "\r\n"
    }

    static func file(_ event: SmartAction.EventDraft) -> URL? {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("Clippy Events", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let url = dir.appendingPathComponent("\(UUID().uuidString).ics")
        let body = ics(title: event.title, start: event.start, duration: event.duration, allDay: event.allDay)
        do { try body.write(to: url, atomically: true, encoding: .utf8) } catch { return nil }
        return url
    }
}

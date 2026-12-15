import Foundation
import SwiftUI

/// CHANGELOG.md, parsed for the What's New list in Settings → Updates.
/// build-app.sh copies the file into Clippy.app/Contents/Resources.
struct ChangelogRelease: Identifiable, Equatable {
    struct NoteGroup: Identifiable, Equatable {
        var title: String
        var items: [String]
        var id: String { title }
    }

    var version: String
    var date: String?
    var notes: [String] = []
    var groups: [NoteGroup] = []
    var id: String { version }

    var isEmpty: Bool { notes.isEmpty && groups.allSatisfy { $0.items.isEmpty } }
}

enum Changelog {
    /// Parses `## 1.2.0` (optionally `## 1.2.0 - 2026-12-01`) sections with
    /// `### Group` headings and `- ` bullets. Text before the first version is ignored.
    static func parse(_ markdown: String) -> [ChangelogRelease] {
        var releases: [ChangelogRelease] = []
        var current: ChangelogRelease?

        func flush() {
            if let c = current, !c.isEmpty { releases.append(c) }
            current = nil
        }

        for raw in markdown.components(separatedBy: .newlines) {
            let line = raw.trimmingCharacters(in: .whitespaces)
            if line.hasPrefix("## ") {
                flush()
                let rest = line.dropFirst(3).trimmingCharacters(in: .whitespaces)
                let parts = rest.split(separator: " ", omittingEmptySubsequences: true)
                guard let first = parts.first else { continue }
                let version = first.trimmingCharacters(in: CharacterSet(charactersIn: "[]v"))
                let date = parts.dropFirst().filter { $0 != "-" && $0 != "–" && $0 != "—" }.joined(separator: " ")
                current = ChangelogRelease(version: version, date: date.isEmpty ? nil : date)
            } else if current == nil {
                continue
            } else if line.hasPrefix("### ") {
                current?.groups.append(.init(title: String(line.dropFirst(4)), items: []))
            } else if line.hasPrefix("- ") || line.hasPrefix("* ") {
                let item = String(line.dropFirst(2))
                if current!.groups.isEmpty { current!.groups.append(.init(title: "What's New", items: [])) }
                current!.groups[current!.groups.count - 1].items.append(item)
            } else if !line.isEmpty {
                current?.notes.append(line)
            }
        }
        flush()
        return releases
    }

    static func bundled(_ bundle: Bundle = .main) -> [ChangelogRelease] {
        guard let url = bundle.url(forResource: "CHANGELOG", withExtension: "md"),
              let text = try? String(contentsOf: url, encoding: .utf8) else { return [] }
        return parse(text)
    }

    /// Colour for a group pill, matching the update window.
    static func tint(for group: String) -> Color {
        switch group.lowercased() {
        case "new", "added": return .blue
        case "improved", "changed", "improvements": return .purple
        case "fixed", "fixes", "bug fixes": return .green
        case "privacy", "security": return .teal
        case "removed", "deprecated": return .orange
        default: return .gray
        }
    }

    static func symbol(for group: String) -> String {
        switch group.lowercased() {
        case "new", "added": return "sparkles"
        case "improved", "changed", "improvements": return "wand.and.stars"
        case "fixed", "fixes", "bug fixes": return "checkmark.circle"
        case "privacy", "security": return "lock.shield"
        case "removed", "deprecated": return "minus.circle"
        default: return "circle.fill"
        }
    }

    /// Renders **bold** and `code` in a bullet.
    static func attributed(_ text: String) -> AttributedString {
        (try? AttributedString(markdown: text, options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace)))
            ?? AttributedString(text)
    }
}

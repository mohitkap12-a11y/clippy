import Foundation

/// A named set of history items, such as "Email replies" or "Addresses".
/// Membership is stored on each item; an item can be in several collections.
struct ClipCollection: Codable, Identifiable, Hashable {
    let id: UUID
    var name: String

    static func cleanName(_ name: String) -> String {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let flat = trimmed.replacingOccurrences(of: "\n", with: " ")
        return flat.isEmpty ? "Untitled" : String(flat.prefix(40))
    }
}

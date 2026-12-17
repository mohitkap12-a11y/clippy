import AppKit
import SwiftUI

enum ClipKind: String, Codable, CaseIterable {
    case text, richText, link, image, file, color, other

    var symbol: String {
        switch self {
        case .text: return "text.alignleft"
        case .richText: return "textformat"
        case .link: return "link"
        case .image: return "photo"
        case .file: return "doc"
        case .color: return "paintpalette"
        case .other: return "square.dashed"
        }
    }

    var tint: Color {
        switch self {
        case .text: return .blue
        case .richText: return .indigo
        case .link: return .teal
        case .image: return .orange
        case .file: return .cyan
        case .color: return .pink
        case .other: return .gray
        }
    }
}

enum ClipFilter: String, CaseIterable, Identifiable {
    case all, text, images, files, links
    var id: String { rawValue }

    var title: String {
        switch self {
        case .all: return "All"
        case .text: return "Text"
        case .images: return "Images"
        case .files: return "Files"
        case .links: return "Links"
        }
    }

    /// Copied image files (PNG, JPEG, HEIC...) count as Images, not Files.
    func matches(_ item: ClipItem) -> Bool {
        switch self {
        case .images: return item.kind == .image || item.isImageFiles
        case .files: return item.kind == .file && !item.isImageFiles
        default: return matches(item.kind)
        }
    }

    func matches(_ kind: ClipKind) -> Bool {
        switch self {
        case .all: return true
        case .text: return kind == .text || kind == .richText || kind == .color
        case .images: return kind == .image
        case .files: return kind == .file
        case .links: return kind == .link
        }
    }
}

struct ClipItem: Identifiable, Codable, Hashable {
    let id: UUID
    var date: Date
    let kind: ClipKind
    let title: String
    let detail: String?
    let plainText: String?
    let sourceBundleID: String?
    let sourceName: String?
    var pinned: Bool
    let hash: String
    /// Pasteboard type identifiers per pasteboard item. Data lives in blob files.
    let entries: [[String]]
    let byteCount: Int
    let hasThumbnail: Bool
    /// Set when several files or images were copied together; one entry each.
    var childTitles: [String]? = nil
    /// Collections this item was added to. Items in a collection are kept
    /// like pinned ones: history limits never clear them.
    var collections: [UUID]? = nil
    /// Text found in an image (on this Mac, with Vision). "" means none was
    /// found; nil means the image hasn't been read yet.
    var recognizedText: String? = nil
    /// When a sensitive copy (a one-time code, card number or key) is cleared
    /// automatically. Pinning it or adding it to a collection keeps it.
    var expiresAt: Date? = nil

    var hasRecognizedText: Bool { !(recognizedText ?? "").isEmpty }

    var isCollected: Bool { !(collections ?? []).isEmpty }
    /// Pinned or in a collection: never cleared automatically.
    var isKept: Bool { pinned || isCollected }

    func isIn(_ collection: UUID) -> Bool { collections?.contains(collection) ?? false }

    var isGroup: Bool { (childTitles?.count ?? 0) > 1 }
    var childCount: Int { childTitles?.count ?? 0 }

    var isOpenable: Bool { kind == .link || kind == .file }

    /// A copy of one or more files that are all images.
    var isImageFiles: Bool {
        guard kind == .file, let paths = plainText?.components(separatedBy: "\n"), !paths.isEmpty else { return false }
        return paths.allSatisfy { ClipCapture.imageExtensions.contains(($0 as NSString).pathExtension.lowercased()) }
    }

    /// The link, or the file paths, for Open.
    func openURLs(child: Int? = nil) -> [URL] {
        guard let text = plainText?.trimmingCharacters(in: .whitespacesAndNewlines) else { return [] }
        switch kind {
        case .link:
            return URL(string: text).map { [$0] } ?? []
        case .file:
            let paths = text.components(separatedBy: "\n")
            let picked = child.flatMap { paths.indices.contains($0) ? [paths[$0]] : nil } ?? paths
            return picked.map { URL(fileURLWithPath: $0) }
        default:
            return []
        }
    }

    var menuTitle: String {
        let flat = title.replacingOccurrences(of: "\n", with: " ")
        return flat.count > 48 ? String(flat.prefix(47)) + "…" : flat
    }

    func matches(query: String) -> Bool {
        let q = query.trimmingCharacters(in: .whitespaces)
        if q.isEmpty { return true }
        if title.localizedCaseInsensitiveContains(q) { return true }
        if let plainText, plainText.localizedCaseInsensitiveContains(q) { return true }
        if let sourceName, sourceName.localizedCaseInsensitiveContains(q) { return true }
        if let detail, detail.localizedCaseInsensitiveContains(q) { return true }
        if let recognizedText, recognizedText.localizedCaseInsensitiveContains(q) { return true }
        return false
    }
}

extension Color {
    init?(hex: String) {
        var s = hex.trimmingCharacters(in: .whitespacesAndNewlines)
        if s.hasPrefix("#") { s.removeFirst() }
        if s.count == 3 { s = s.map { "\($0)\($0)" }.joined() }
        guard s.count == 6, let v = UInt32(s, radix: 16) else { return nil }
        self.init(
            red: Double((v >> 16) & 0xFF) / 255,
            green: Double((v >> 8) & 0xFF) / 255,
            blue: Double(v & 0xFF) / 255
        )
    }
}

extension NSImage {
    func thumbnail(maxSide: CGFloat) -> NSImage {
        let s = size
        guard s.width > 0, s.height > 0 else { return self }
        let scale = min(1, maxSide / max(s.width, s.height))
        let target = NSSize(width: max(1, (s.width * scale).rounded()), height: max(1, (s.height * scale).rounded()))
        let rep = NSBitmapImageRep(
            bitmapDataPlanes: nil, pixelsWide: Int(target.width), pixelsHigh: Int(target.height),
            bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
            colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0
        )
        guard let rep else { return self }
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
        NSGraphicsContext.current?.imageInterpolation = .high
        draw(in: NSRect(origin: .zero, size: target), from: .zero, operation: .copy, fraction: 1)
        NSGraphicsContext.restoreGraphicsState()
        let out = NSImage(size: target)
        out.addRepresentation(rep)
        return out
    }

    func pngData() -> Data? {
        if let rep = representations.first as? NSBitmapImageRep {
            return rep.representation(using: .png, properties: [:])
        }
        guard let tiff = tiffRepresentation, let rep = NSBitmapImageRep(data: tiff) else { return nil }
        return rep.representation(using: .png, properties: [:])
    }
}

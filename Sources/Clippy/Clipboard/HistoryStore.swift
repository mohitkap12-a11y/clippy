import AppKit
import Combine

/// Keeps clipboard history on disk:
/// ~/Library/Application Support/Clippy/index.json plus one folder of raw
/// pasteboard data per item.
final class HistoryStore: ObservableObject {
    static let shared = HistoryStore()

    @Published private(set) var items: [ClipItem] = []

    private let indexURL: URL
    private let blobsURL: URL
    private let thumbCache = NSCache<NSString, NSImage>()
    private var trimTimer: Timer?

    /// Item limit and age limit in days (0 = keep forever). Read from
    /// Settings by default; tests set their own.
    var limits: () -> (maxItems: Int, retentionDays: Int) = { (Prefs.maxItems, Prefs.retentionDays) }

    static var defaultBaseURL: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Clippy", isDirectory: true)
    }

    private convenience init() {
        self.init(baseURL: Self.defaultBaseURL, autoTrim: true)
    }

    init(baseURL base: URL, autoTrim: Bool = false) {
        indexURL = base.appendingPathComponent("index.json")
        blobsURL = base.appendingPathComponent("Blobs", isDirectory: true)
        try? FileManager.default.createDirectory(at: blobsURL, withIntermediateDirectories: true)
        load()
        guard autoTrim else { return }
        trim()
        trimTimer = Timer.scheduledTimer(withTimeInterval: 3600, repeats: true) { [weak self] _ in
            self?.trim()
        }
    }

    // MARK: Persistence

    private func load() {
        guard let data = try? Data(contentsOf: indexURL) else { return }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        if let decoded = try? decoder.decode([ClipItem].self, from: data) {
            items = decoded
        }
    }

    private func save() {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        guard let data = try? encoder.encode(items) else { return }
        try? data.write(to: indexURL, options: .atomic)
    }

    private func folder(for id: UUID) -> URL {
        blobsURL.appendingPathComponent(id.uuidString, isDirectory: true)
    }

    // MARK: Mutations

    func add(_ clip: CapturedClip) {
        if let idx = items.firstIndex(where: { $0.hash == clip.hash }) {
            var existing = items.remove(at: idx)
            existing.date = Date()
            items.insert(existing, at: 0)
            save()
            return
        }

        let id = UUID()
        let dir = folder(for: id)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)

        var typeEntries: [[String]] = []
        for (i, reps) in clip.entries.enumerated() {
            var names: [String] = []
            for (j, rep) in reps.enumerated() {
                try? rep.1.write(to: dir.appendingPathComponent("\(i)-\(j).bin"))
                names.append(rep.0)
            }
            typeEntries.append(names)
        }

        var hasThumb = false
        if let png = clip.thumbnail?.pngData() {
            hasThumb = (try? png.write(to: dir.appendingPathComponent("thumb.png"))) != nil
        }
        for (i, thumb) in clip.childThumbnails.enumerated() {
            if let png = thumb?.pngData() {
                try? png.write(to: dir.appendingPathComponent("thumb-\(i).png"))
            }
        }

        let item = ClipItem(
            id: id, date: Date(), kind: clip.kind, title: clip.title, detail: clip.detail,
            plainText: clip.plainText, sourceBundleID: clip.sourceBundleID, sourceName: clip.sourceName,
            pinned: false, hash: clip.hash, entries: typeEntries, byteCount: clip.byteCount,
            hasThumbnail: hasThumb,
            childTitles: clip.childTitles.count > 1 ? clip.childTitles : nil
        )
        items.insert(item, at: 0)
        trim()
        save()
    }

    func togglePin(_ item: ClipItem) {
        guard let idx = items.firstIndex(where: { $0.id == item.id }) else { return }
        items[idx].pinned.toggle()
        save()
    }

    func delete(_ item: ClipItem) {
        items.removeAll { $0.id == item.id }
        removeFiles(item)
        save()
    }

    func clear(keepPinned: Bool) {
        let removed = items.filter { !(keepPinned && $0.pinned) }
        items = keepPinned ? items.filter(\.pinned) : []
        removed.forEach(removeFiles)
        save()
    }

    /// Applies the item limit and the age limit. Pinned items are never removed.
    func trim(now: Date = Date()) {
        let (maxItems, days) = limits()
        let cutoff: Date? = days > 0 ? now.addingTimeInterval(-Double(days) * 86_400) : nil

        var kept: [ClipItem] = []
        var removed: [ClipItem] = []
        var count = 0
        for item in items {
            if item.pinned { kept.append(item); continue }
            if let cutoff, item.date < cutoff { removed.append(item); continue }
            if count >= maxItems { removed.append(item); continue }
            count += 1
            kept.append(item)
        }
        guard !removed.isEmpty else { return }
        items = kept
        removed.forEach(removeFiles)
        save()
    }

    private func removeFiles(_ item: ClipItem) {
        thumbCache.removeAllObjects()
        try? FileManager.default.removeItem(at: folder(for: item.id))
    }

    // MARK: Reading

    func entries(for item: ClipItem) -> [[(NSPasteboard.PasteboardType, Data)]] {
        let dir = folder(for: item.id)
        return item.entries.enumerated().map { i, types in
            types.enumerated().compactMap { j, type in
                guard let data = try? Data(contentsOf: dir.appendingPathComponent("\(i)-\(j).bin")) else { return nil }
                return (NSPasteboard.PasteboardType(type), data)
            }
        }
    }

    func thumbnail(for item: ClipItem, child: Int? = nil) -> NSImage? {
        let name = child.map { "thumb-\($0).png" } ?? "thumb.png"
        guard child != nil || item.hasThumbnail else { return nil }
        let key = "\(item.id.uuidString)/\(name)" as NSString
        if let cached = thumbCache.object(forKey: key) { return cached }
        guard let img = NSImage(contentsOf: folder(for: item.id).appendingPathComponent(name)) else { return nil }
        thumbCache.setObject(img, forKey: key)
        return img
    }

    var totalBytes: Int { items.reduce(0) { $0 + $1.byteCount } }
}

import AppKit
import Combine

/// Keeps clipboard history on disk:
/// ~/Library/Application Support/Clippy/index.json plus one folder of raw
/// pasteboard data per item.
final class HistoryStore: ObservableObject {
    static let shared = HistoryStore()

    @Published private(set) var items: [ClipItem] = []
    @Published private(set) var collections: [ClipCollection] = []

    private let indexURL: URL
    private let collectionsURL: URL
    private let blobsURL: URL
    private let thumbCache = NSCache<NSString, NSImage>()
    private var trimTimer: Timer?

    /// Item limit and age limit in days (0 = keep forever). Read from
    /// Settings by default; tests set their own.
    var limits: () -> (maxItems: Int, retentionDays: Int) = { (Prefs.maxItems, Prefs.retentionDays) }
    /// How long sensitive copies stay, or nil to keep them like any other.
    var sensitiveLifetime: () -> TimeInterval? = { Prefs.autoClearSensitive ? Prefs.sensitiveClearMinutes * 60 : nil }
    private var expiryTimer: Timer?

    static var defaultBaseURL: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Clippy", isDirectory: true)
    }

    private convenience init() {
        self.init(baseURL: Self.defaultBaseURL, autoTrim: true)
    }

    init(baseURL base: URL, autoTrim: Bool = false) {
        indexURL = base.appendingPathComponent("index.json")
        collectionsURL = base.appendingPathComponent("collections.json")
        blobsURL = base.appendingPathComponent("Blobs", isDirectory: true)
        try? FileManager.default.createDirectory(at: blobsURL, withIntermediateDirectories: true)
        load()
        guard autoTrim else { return }
        trim()
        trimTimer = Timer.scheduledTimer(withTimeInterval: 3600, repeats: true) { [weak self] _ in
            self?.trim()
        }
        expiryTimer = Timer.scheduledTimer(withTimeInterval: 15, repeats: true) { [weak self] _ in
            self?.removeExpired()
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
        if let data = try? Data(contentsOf: collectionsURL),
           let decoded = try? JSONDecoder().decode([ClipCollection].self, from: data) {
            collections = decoded
        }
    }

    private func saveCollections() {
        guard let data = try? JSONEncoder().encode(collections) else { return }
        try? data.write(to: collectionsURL, options: .atomic)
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

    func add(_ clip: CapturedClip, now: Date = Date()) {
        let expiry = expiryDate(for: clip, now: now)
        if let idx = items.firstIndex(where: { $0.hash == clip.hash }) {
            var existing = items.remove(at: idx)
            existing.date = now
            existing.expiresAt = existing.isKept ? nil : expiry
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
            id: id, date: now, kind: clip.kind, title: clip.title, detail: clip.detail,
            plainText: clip.plainText, sourceBundleID: clip.sourceBundleID, sourceName: clip.sourceName,
            pinned: false, hash: clip.hash, entries: typeEntries, byteCount: clip.byteCount,
            hasThumbnail: hasThumb,
            childTitles: clip.childTitles.count > 1 ? clip.childTitles : nil,
            expiresAt: expiry
        )
        items.insert(item, at: 0)
        trim()
        save()
    }

    func togglePin(_ item: ClipItem) {
        guard let idx = items.firstIndex(where: { $0.id == item.id }) else { return }
        items[idx].pinned.toggle()
        if items[idx].pinned { items[idx].expiresAt = nil }
        save()
    }

    func delete(_ item: ClipItem) {
        items.removeAll { $0.id == item.id }
        removeFiles(item)
        save()
    }

    /// `keepPinned` keeps pinned items and items in collections.
    func clear(keepPinned: Bool) {
        let removed = items.filter { !(keepPinned && $0.isKept) }
        items = keepPinned ? items.filter(\.isKept) : []
        removed.forEach(removeFiles)
        save()
    }

    /// Applies the item limit and the age limit. Pinned items and items in a
    /// collection are never removed.
    func trim(now: Date = Date()) {
        removeExpired(now: now)
        let (maxItems, days) = limits()
        let cutoff: Date? = days > 0 ? now.addingTimeInterval(-Double(days) * 86_400) : nil

        var kept: [ClipItem] = []
        var removed: [ClipItem] = []
        var count = 0
        for item in items {
            if item.isKept { kept.append(item); continue }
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

    // MARK: Collections

    @discardableResult
    func createCollection(named name: String) -> ClipCollection {
        let collection = ClipCollection(id: UUID(), name: ClipCollection.cleanName(name))
        collections.append(collection)
        saveCollections()
        return collection
    }

    func renameCollection(_ id: UUID, to name: String) {
        guard let idx = collections.firstIndex(where: { $0.id == id }) else { return }
        collections[idx].name = ClipCollection.cleanName(name)
        saveCollections()
    }

    /// Removes the collection. Its items stay in history and follow the
    /// usual limits again, unless pinned or in another collection.
    func deleteCollection(_ id: UUID) {
        collections.removeAll { $0.id == id }
        for i in items.indices where items[i].isIn(id) {
            items[i].collections?.removeAll { $0 == id }
            if items[i].collections?.isEmpty == true { items[i].collections = nil }
        }
        saveCollections()
        save()
    }

    func moveCollection(_ id: UUID, by delta: Int) {
        guard let idx = collections.firstIndex(where: { $0.id == id }) else { return }
        let target = min(max(idx + delta, 0), collections.count - 1)
        guard target != idx else { return }
        collections.insert(collections.remove(at: idx), at: target)
        saveCollections()
    }

    func setItem(_ item: ClipItem, in collection: UUID, _ member: Bool) {
        guard let idx = items.firstIndex(where: { $0.id == item.id }),
              collections.contains(where: { $0.id == collection }) else { return }
        var list = items[idx].collections ?? []
        if member {
            guard !list.contains(collection) else { return }
            list.append(collection)
        } else {
            list.removeAll { $0 == collection }
        }
        items[idx].collections = list.isEmpty ? nil : list
        if member { items[idx].expiresAt = nil }
        save()
    }

    func toggleItem(_ item: ClipItem, in collection: UUID) {
        let current = items.first { $0.id == item.id }?.isIn(collection) ?? false
        setItem(item, in: collection, !current)
    }

    func items(in collection: UUID) -> [ClipItem] {
        items.filter { $0.isIn(collection) }
    }

    func collection(_ id: UUID?) -> ClipCollection? {
        guard let id else { return nil }
        return collections.first { $0.id == id }
    }

    // MARK: Sensitive copies and text in images

    private func expiryDate(for clip: CapturedClip, now: Date) -> Date? {
        guard let lifetime = sensitiveLifetime(), let text = clip.plainText,
              [.text, .richText, .other].contains(clip.kind),
              SensitiveCopy.detect(text, sourceBundleID: clip.sourceBundleID) != nil else { return nil }
        return now.addingTimeInterval(lifetime)
    }

    /// Clears sensitive copies whose time is up. Pinned items and items in a
    /// collection stay.
    func removeExpired(now: Date = Date()) {
        let expired = items.filter { !$0.isKept && ($0.expiresAt.map { $0 <= now } ?? false) }
        guard !expired.isEmpty else { return }
        let ids = Set(expired.map(\.id))
        items.removeAll { ids.contains($0.id) }
        expired.forEach(removeFiles)
        save()
    }

    /// Turning auto-clear off keeps everything already waiting to be cleared.
    func cancelExpiries() {
        guard items.contains(where: { $0.expiresAt != nil }) else { return }
        for i in items.indices { items[i].expiresAt = nil }
        save()
    }

    func setRecognizedText(_ text: String?, for id: UUID) {
        guard let idx = items.firstIndex(where: { $0.id == id }) else { return }
        items[idx].recognizedText = text
        save()
    }

    /// Images an older version found no text in are read again.
    func forgetEmptyRecognizedText() {
        guard items.contains(where: { $0.recognizedText == "" }) else { return }
        for i in items.indices where items[i].recognizedText == "" { items[i].recognizedText = nil }
        save()
    }

    /// Forgets text found in images (Find text in images was turned off).
    func clearRecognizedText() {
        guard items.contains(where: { $0.recognizedText != nil }) else { return }
        for i in items.indices { items[i].recognizedText = nil }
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

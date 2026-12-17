import AppKit
import Vision
import Combine

/// Reads the text in copied images with Apple's Vision framework, on this
/// Mac, so screenshots turn up in search and can be copied as text. Runs one
/// image at a time in the background, newest copies first.
final class TextRecognizer: ObservableObject {
    static let shared = TextRecognizer()

    /// Where an image is in being read. Items not listed are done (or not
    /// images).
    enum ReadState: Equatable {
        case waiting
        case reading
        /// The image couldn't be opened; `protected` when it's a file in a
        /// folder Clippy needs Full Disk Access (or your OK) to read.
        case unreadable(protected: Bool)
    }

    @Published private(set) var states: [UUID: ReadState] = [:]

    private let queue = DispatchQueue(label: "Clippy.TextRecognizer", qos: .userInitiated)
    /// Waiting jobs; the last one runs next, so a fresh copy jumps ahead of
    /// older images being read in the background.
    private var jobs: [Job] = []
    private var working = false

    private struct Job {
        let item: ClipItem
        let store: HistoryStore
        let allowProtected: Bool
    }

    /// Raised when recognition improves, so images read by an older version
    /// and found to have no text are read again.
    static let revision = 3
    static let revisionKey = "textRecognizerRevision"

    func state(for item: ClipItem) -> ReadState? { states[item.id] }

    /// Reads any images in the store that haven't been read yet, newest first,
    /// behind anything copied meanwhile.
    func scan(_ store: HistoryStore = .shared, defaults: UserDefaults = .standard) {
        guard Prefs.findTextInImages else { return }
        if defaults.integer(forKey: Self.revisionKey) < Self.revision {
            store.forgetEmptyRecognizedText()
            defaults.set(Self.revision, forKey: Self.revisionKey)
        }
        for item in store.items where item.recognizedText == nil && Self.isCandidate(item) {
            add(Job(item: item, store: store, allowProtected: false), first: false)
        }
        pump()
    }

    /// A new copy: read it before anything else waiting.
    func enqueue(_ item: ClipItem, store: HistoryStore = .shared) {
        guard Prefs.findTextInImages, item.recognizedText == nil, Self.isCandidate(item) else { return }
        add(Job(item: item, store: store, allowProtected: false), first: true)
        pump()
    }

    /// Right-click → Read Text Again. Also opens files in protected folders;
    /// macOS may ask once for that folder, which is expected after a click.
    func readAgain(_ item: ClipItem, store: HistoryStore = .shared) {
        guard Self.isCandidate(item) else { return }
        store.setRecognizedText(nil, for: item.id)
        var fresh = item
        fresh.recognizedText = nil
        jobs.removeAll { $0.item.id == item.id }
        states[item.id] = nil
        add(Job(item: fresh, store: store, allowProtected: true), first: true)
        pump()
    }

    private func add(_ job: Job, first: Bool) {
        let id = job.item.id
        if let state = states[id], state == .reading { return }
        if let idx = jobs.firstIndex(where: { $0.item.id == id }) {
            guard first else { return }
            jobs.remove(at: idx)
        }
        if first { jobs.append(job) } else { jobs.insert(job, at: 0) }
        states[id] = .waiting
    }

    private func pump() {
        guard !working, let job = jobs.popLast() else { return }
        working = true
        states[job.item.id] = .reading
        queue.async { [weak self] in
            let found = Self.images(for: job.item, store: job.store, allowProtected: job.allowProtected)
            let text: String? = found.images.isEmpty ? nil
                : found.images.compactMap { Self.recognize($0) }.filter { !$0.isEmpty }.joined(separator: "\n\n")
            DispatchQueue.main.async {
                guard let self else { return }
                self.working = false
                if let text {
                    self.states[job.item.id] = nil
                    job.store.setRecognizedText(text, for: job.item.id)
                } else {
                    // Couldn't open it: say why, and leave it unread so the
                    // next launch tries again.
                    self.states[job.item.id] = .unreadable(protected: found.blockedByPrivacy)
                }
                self.pump()
            }
        }
    }

    static func isCandidate(_ item: ClipItem) -> Bool {
        item.kind == .image || item.isImageFiles
    }

    /// The full-size images of an item: any image data on the copy, or the
    /// image files themselves. Files in protected folders are skipped without
    /// Full Disk Access unless `allowProtected`, so background reading never
    /// makes macOS ask for access.
    static func images(for item: ClipItem, store: HistoryStore, allowProtected: Bool = false)
        -> (images: [CGImage], blockedByPrivacy: Bool) {
        if item.kind == .image {
            let images = store.entries(for: item).compactMap { reps -> CGImage? in
                // The usual image types first, then anything else that decodes
                // (WebP, BMP, PDF, app-specific types...).
                for type in ClipCapture.imageTypes {
                    if let data = reps.first(where: { $0.0 == type })?.1, let img = cgImage(data) { return img }
                }
                for (_, data) in reps where data.count > 64 {
                    if let img = cgImage(data) { return img }
                }
                return nil
            }
            return (images, false)
        }
        let canRead = allowProtected || Permissions.fullDiskAccessGranted
        var blocked = false
        let images = item.openURLs().prefix(20).compactMap { url -> CGImage? in
            if !canRead, Permissions.isPrivacyProtected(url) { blocked = true; return nil }
            guard let size = (try? url.resourceValues(forKeys: [.fileSizeKey]))?.fileSize, size < 60_000_000,
                  let data = try? Data(contentsOf: url) else { return nil }
            return cgImage(data)
        }
        return (images, blocked && images.isEmpty)
    }

    static func cgImage(_ data: Data) -> CGImage? {
        guard let src = CGImageSourceCreateWithData(data as CFData, nil), CGImageSourceGetCount(src) > 0 else { return nil }
        return CGImageSourceCreateImageAtIndex(src, 0, nil)
    }

    /// Taller images (long scrolling screenshots) are read in strips this
    /// high, overlapping a little so no line is cut in half.
    static let stripHeight = 2_400
    static let stripOverlap = 120

    /// The lines of text Vision finds, top to bottom. Empty when none, nil
    /// when Vision failed.
    static func recognize(_ image: CGImage) -> String? {
        guard image.height > stripHeight + stripOverlap else { return recognizeWhole(image) }
        var lines: [String] = []
        var top = 0
        var anySucceeded = false
        while top < image.height {
            let height = min(stripHeight + stripOverlap, image.height - top)
            if let strip = image.cropping(to: CGRect(x: 0, y: top, width: image.width, height: height)),
               let text = recognizeWhole(strip) {
                anySucceeded = true
                for line in text.components(separatedBy: "\n") where !line.isEmpty {
                    // A line in the overlap is read twice; keep it once.
                    if lines.suffix(4).contains(line) { continue }
                    lines.append(line)
                }
            }
            top += stripHeight
        }
        return anySucceeded ? lines.joined(separator: "\n") : nil
    }

    private static func recognizeWhole(_ image: CGImage) -> String? {
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.usesLanguageCorrection = true
        request.automaticallyDetectsLanguage = true
        // Vision skips text shorter than 1/32 of the image by default. On a
        // full-screen Retina screenshot that is about 60 pixels, bigger than
        // ordinary text, so look for text down to about 8 pixels tall.
        request.minimumTextHeight = minimumTextHeight(forImageHeight: image.height)
        let handler = VNImageRequestHandler(cgImage: image, options: [:])
        do { try handler.perform([request]) } catch { return nil }
        let lines = (request.results ?? []).compactMap { $0.topCandidates(1).first?.string }
        return lines.joined(separator: "\n")
    }

    static func minimumTextHeight(forImageHeight height: Int) -> Float {
        min(1.0 / 32, 8 / Float(max(height, 1)))
    }
}

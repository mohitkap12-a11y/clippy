import AppKit
import Vision

/// Reads the text in copied images with Apple's Vision framework, on this
/// Mac, so screenshots turn up in search and can be copied as text. Runs one
/// image at a time in the background.
final class TextRecognizer {
    static let shared = TextRecognizer()

    private let queue = DispatchQueue(label: "Clippy.TextRecognizer", qos: .utility)
    private var pending = Set<UUID>()
    /// Items whose images couldn't be opened this session (a file that moved,
    /// or one in a protected folder). Tried again on the next launch.
    private var unreadable = Set<UUID>()

    /// Raised when recognition improves, so images read by an older version
    /// and found to have no text are read again.
    static let revision = 2
    static let revisionKey = "textRecognizerRevision"

    /// Reads any images in the store that haven't been read yet.
    func scan(_ store: HistoryStore = .shared, defaults: UserDefaults = .standard) {
        guard Prefs.findTextInImages else { return }
        if defaults.integer(forKey: Self.revisionKey) < Self.revision {
            store.forgetEmptyRecognizedText()
            defaults.set(Self.revision, forKey: Self.revisionKey)
        }
        for item in store.items where item.recognizedText == nil && Self.isCandidate(item) {
            enqueue(item, store: store)
        }
    }

    func enqueue(_ item: ClipItem, store: HistoryStore = .shared) {
        guard Prefs.findTextInImages, item.recognizedText == nil, Self.isCandidate(item),
              !unreadable.contains(item.id), pending.insert(item.id).inserted else { return }
        queue.async { [weak self] in
            let images = Self.images(for: item, store: store)
            // Nothing could be opened: leave it unread rather than "no text".
            let text: String? = images.isEmpty ? nil
                : images.compactMap { Self.recognize($0) }.filter { !$0.isEmpty }.joined(separator: "\n\n")
            DispatchQueue.main.async {
                guard let self else { return }
                self.pending.remove(item.id)
                if let text {
                    store.setRecognizedText(text, for: item.id)
                } else {
                    self.unreadable.insert(item.id)
                }
            }
        }
    }

    static func isCandidate(_ item: ClipItem) -> Bool {
        item.kind == .image || item.isImageFiles
    }

    /// The full-size images of an item: pasteboard image data, or the image
    /// files themselves (skipping protected folders without Full Disk Access,
    /// so reading never triggers a macOS prompt).
    static func images(for item: ClipItem, store: HistoryStore) -> [CGImage] {
        if item.kind == .image {
            return store.entries(for: item).compactMap { reps in
                for type in ClipCapture.imageTypes {
                    if let data = reps.first(where: { $0.0 == type })?.1, let img = cgImage(data) { return img }
                }
                return nil
            }
        }
        let canRead = Permissions.fullDiskAccessGranted
        return item.openURLs().prefix(20).compactMap { url in
            guard canRead || !Permissions.isPrivacyProtected(url),
                  let size = (try? url.resourceValues(forKeys: [.fileSizeKey]))?.fileSize, size < 40_000_000,
                  let data = try? Data(contentsOf: url) else { return nil }
            return cgImage(data)
        }
    }

    private static func cgImage(_ data: Data) -> CGImage? {
        guard let src = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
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

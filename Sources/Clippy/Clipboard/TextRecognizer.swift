import AppKit
import Vision

/// Reads the text in copied images with Apple's Vision framework, on this
/// Mac, so screenshots turn up in search and can be copied as text. Runs one
/// image at a time in the background.
final class TextRecognizer {
    static let shared = TextRecognizer()

    private let queue = DispatchQueue(label: "Clippy.TextRecognizer", qos: .utility)
    private var pending = Set<UUID>()

    /// Reads any images in the store that haven't been read yet.
    func scan(_ store: HistoryStore = .shared) {
        guard Prefs.findTextInImages else { return }
        for item in store.items where item.recognizedText == nil && Self.isCandidate(item) {
            enqueue(item, store: store)
        }
    }

    func enqueue(_ item: ClipItem, store: HistoryStore = .shared) {
        guard Prefs.findTextInImages, item.recognizedText == nil, Self.isCandidate(item), pending.insert(item.id).inserted else { return }
        queue.async { [weak self] in
            let images = Self.images(for: item, store: store)
            let text = images.compactMap { Self.recognize($0) }.filter { !$0.isEmpty }.joined(separator: "\n\n")
            DispatchQueue.main.async {
                self?.pending.remove(item.id)
                store.setRecognizedText(text, for: item.id)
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

    /// The lines of text Vision finds, top to bottom. Empty when none.
    static func recognize(_ image: CGImage) -> String? {
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.usesLanguageCorrection = true
        request.automaticallyDetectsLanguage = true
        let handler = VNImageRequestHandler(cgImage: image, options: [:])
        do { try handler.perform([request]) } catch { return nil }
        let lines = (request.results ?? []).compactMap { $0.topCandidates(1).first?.string }
        return lines.joined(separator: "\n")
    }
}

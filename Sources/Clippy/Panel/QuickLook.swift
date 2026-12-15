import AppKit
import Quartz

/// Turns a history item into files Quick Look can show. Copied files preview
/// in place; everything else (images, PDFs, rich text, text, colours) is
/// written to a temporary folder first.
enum PreviewFiles {
    static var folder: URL {
        FileManager.default.temporaryDirectory.appendingPathComponent("ClippyPreview", isDirectory: true)
    }

    static func clearCache() {
        try? FileManager.default.removeItem(at: folder)
    }

    /// Best representation first.
    private static let preferred: [(type: String, ext: String)] = [
        ("com.adobe.pdf", "pdf"),
        ("public.png", "png"),
        ("public.jpeg", "jpg"),
        ("public.heic", "heic"),
        ("com.compuserve.gif", "gif"),
        ("public.tiff", "tiff"),
        ("public.rtf", "rtf"),
        ("public.html", "html"),
        ("public.utf8-plain-text", "txt"),
    ]

    static func urls(for item: ClipItem, child: Int?, store: HistoryStore = .shared) -> [URL] {
        if item.kind == .file {
            return item.openURLs(child: child).filter { FileManager.default.fileExists(atPath: $0.path) }
        }

        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let base = item.id.uuidString

        if item.kind == .color, let png = swatch(hex: item.title) {
            let url = folder.appendingPathComponent("\(base)-colour.png")
            try? png.write(to: url, options: .atomic)
            return [url]
        }

        let entries = store.entries(for: item)
        let indices = child.map { [$0] } ?? Array(entries.indices)
        return indices.compactMap { i -> URL? in
            guard entries.indices.contains(i) else { return nil }
            let reps = entries[i]
            for (type, ext) in preferred {
                guard let data = reps.first(where: { $0.0.rawValue == type })?.1 else { continue }
                let url = folder.appendingPathComponent("\(base)-\(i).\(ext)")
                try? data.write(to: url, options: .atomic)
                return url
            }
            return nil
        }
    }

    private static func swatch(hex: String) -> Data? {
        var s = hex.trimmingCharacters(in: .whitespaces)
        if s.hasPrefix("#") { s.removeFirst() }
        if s.count == 3 { s = s.map { "\($0)\($0)" }.joined() }
        guard s.count == 6, let v = UInt32(s, radix: 16) else { return nil }
        let color = NSColor(
            srgbRed: CGFloat((v >> 16) & 0xFF) / 255, green: CGFloat((v >> 8) & 0xFF) / 255,
            blue: CGFloat(v & 0xFF) / 255, alpha: 1
        )
        guard let rep = NSBitmapImageRep(
            bitmapDataPlanes: nil, pixelsWide: 512, pixelsHigh: 512, bitsPerSample: 8,
            samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
            bytesPerRow: 0, bitsPerPixel: 0
        ) else { return nil }
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
        color.setFill()
        NSRect(x: 0, y: 0, width: 512, height: 512).fill()
        NSGraphicsContext.restoreGraphicsState()
        return rep.representation(using: .png, properties: [:])
    }
}

/// Feeds the macOS Quick Look panel with the highlighted item.
final class PreviewController: NSObject, QLPreviewPanelDataSource, QLPreviewPanelDelegate {
    static let shared = PreviewController()

    private(set) var urls: [URL] = []

    static var isVisible: Bool {
        QLPreviewPanel.sharedPreviewPanelExists() && (QLPreviewPanel.shared()?.isVisible ?? false)
    }

    func load(item: ClipItem?, child: Int?) {
        urls = item.map { PreviewFiles.urls(for: $0, child: child) } ?? []
        if Self.isVisible {
            QLPreviewPanel.shared()?.reloadData()
        }
    }

    func show() {
        guard let panel = QLPreviewPanel.shared() else { return }
        // Above Clippy's popup, which sits at pop-up-menu level.
        panel.level = NSWindow.Level(rawValue: NSWindow.Level.popUpMenu.rawValue + 1)
        panel.dataSource = self
        panel.delegate = self
        panel.hidesOnDeactivate = false
        panel.reloadData()
        panel.makeKeyAndOrderFront(nil)
    }

    func hide() {
        guard Self.isVisible else { return }
        QLPreviewPanel.shared()?.orderOut(nil)
    }

    // MARK: QLPreviewPanelDataSource

    func numberOfPreviewItems(in panel: QLPreviewPanel!) -> Int {
        urls.count
    }

    func previewPanel(_ panel: QLPreviewPanel!, previewItemAt index: Int) -> QLPreviewItem! {
        urls.indices.contains(index) ? urls[index] as NSURL : nil
    }

    // MARK: QLPreviewPanelDelegate

    func windowWillClose(_ notification: Notification) {
        DispatchQueue.main.async { PanelController.shared.previewDidClose() }
    }

    /// When Quick Look has keyboard focus, Clippy's keys still work there.
    func previewPanel(_ panel: QLPreviewPanel!, handle event: NSEvent!) -> Bool {
        guard let event, event.type == .keyDown else { return false }
        return PanelController.shared.handlePreviewKey(event)
    }
}

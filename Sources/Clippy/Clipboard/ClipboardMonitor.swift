import AppKit

/// macOS has no clipboard-change notification, so Clippy checks the
/// pasteboard's change counter a few times a second. It costs next to nothing.
final class ClipboardMonitor {
    static let shared = ClipboardMonitor()

    private var timer: Timer?
    private var lastChangeCount = NSPasteboard.general.changeCount
    /// Change count of Clippy's own last write (choosing an item from history):
    /// still recorded, but without the copy sound.
    private var ownChangeCount: Int?

    /// Change count of a write that shouldn't be saved at all (transformed text).
    private var unrecordedChangeCount: Int?

    func markOwnWrite(_ changeCount: Int, record: Bool = true) {
        ownChangeCount = changeCount
        unrecordedChangeCount = record ? nil : changeCount
    }

    func start() {
        guard timer == nil else { return }
        let t = Timer(timeInterval: 0.35, repeats: true) { [weak self] _ in self?.tick() }
        t.tolerance = 0.1
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    func stop() {
        timer?.invalidate()
        timer = nil
    }

    private func tick() {
        let pb = NSPasteboard.general
        guard pb.changeCount != lastChangeCount else { return }
        lastChangeCount = pb.changeCount
        guard !Prefs.paused, pb.changeCount != unrecordedChangeCount else { return }
        // Copies made in an ignored app (password managers...) are never read.
        if pb.changeCount != ownChangeCount,
           IgnoredApps.contains(NSWorkspace.shared.frontmostApplication?.bundleIdentifier) { return }
        if let clip = ClipCapture.capture(pb, ignoreConfidential: Prefs.ignoreConfidential) {
            HistoryStore.shared.add(clip)
            if let added = HistoryStore.shared.items.first { TextRecognizer.shared.enqueue(added) }
            if pb.changeCount != ownChangeCount { CopySoundPlayer.shared.copyRegistered() }
        }
    }
}

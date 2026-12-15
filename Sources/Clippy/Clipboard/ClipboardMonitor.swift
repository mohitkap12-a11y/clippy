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

    func markOwnWrite(_ changeCount: Int) { ownChangeCount = changeCount }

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
        guard !Prefs.paused else { return }
        if let clip = ClipCapture.capture(pb, ignoreConfidential: Prefs.ignoreConfidential) {
            HistoryStore.shared.add(clip)
            if pb.changeCount != ownChangeCount { CopySoundPlayer.shared.copyRegistered() }
        }
    }
}

import AppKit
import Carbon.HIToolbox

enum Paster {
    /// Marks the ⌘V events Clippy posts, so the ⌘V interceptor lets them through.
    static let syntheticMarker: Int64 = 0x434C_5059 // "CLPY"

    /// `child` picks one item out of a group (one of several files or images
    /// copied together); nil copies everything.
    static func copy(
        _ item: ClipItem, child: Int? = nil, plainText: Bool,
        to pb: NSPasteboard = .general, store: HistoryStore = .shared
    ) {
        defer { if pb.name == .general { ClipboardMonitor.shared.markOwnWrite(pb.changeCount) } }
        pb.clearContents()

        var text = item.plainText
        if let child, item.kind == .file, let lines = text?.components(separatedBy: "\n"), lines.indices.contains(child) {
            text = lines[child]
        }
        if plainText || item.entries.isEmpty, let text {
            pb.setString(text, forType: .string)
            return
        }

        var entries = store.entries(for: item)
        if let child, entries.indices.contains(child) { entries = [entries[child]] }
        let pbItems: [NSPasteboardItem] = entries.compactMap { reps in
            guard !reps.isEmpty else { return nil }
            let pbItem = NSPasteboardItem()
            for (type, data) in reps { pbItem.setData(data, forType: type) }
            return pbItem
        }
        if pbItems.isEmpty, let text {
            pb.setString(text, forType: .string)
        } else {
            pb.writeObjects(pbItems)
        }
    }

    /// Puts the item on the clipboard, closes the popup and, when allowed,
    /// sends ⌘V to the app that was in front.
    static func paste(_ item: ClipItem, child: Int? = nil, plainText: Bool) {
        let previous = PanelController.shared.previousApp
        PanelController.shared.hide()
        copy(item, child: child, plainText: plainText)
        sendPaste(to: previous)
    }

    /// Puts plain text on the clipboard (a transformed item, for example)
    /// without adding it to history.
    static func copy(text: String, record: Bool = false, to pb: NSPasteboard = .general) {
        defer { if pb.name == .general { ClipboardMonitor.shared.markOwnWrite(pb.changeCount, record: record) } }
        pb.clearContents()
        pb.setString(text, forType: .string)
    }

    /// Pastes text that isn't in history as it is, such as a transformed item.
    static func paste(text: String) {
        let previous = PanelController.shared.previousApp
        PanelController.shared.hide()
        copy(text: text)
        sendPaste(to: previous)
    }

    private static func sendPaste(to previous: NSRunningApplication?) {
        guard Prefs.pasteDirectly else { return }
        guard Permissions.accessibilityGranted else {
            Permissions.promptAccessibility()
            return
        }
        // Clicking into Quick Look can make Clippy the active app; hand focus
        // back to the app you were in before sending ⌘V.
        var delay = 0.08
        if NSApp.isActive {
            NSApp.hide(nil)
            previous?.activate()
            delay = 0.25
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + delay) { postCommandV() }
    }

    /// Opens a link in the browser, or files in their default app.
    static func open(_ item: ClipItem, child: Int? = nil) {
        let urls = item.openURLs(child: child)
        guard !urls.isEmpty else { return }
        PanelController.shared.hide()
        urls.forEach { NSWorkspace.shared.open($0) }
    }

    static func postCommandV() {
        let source = CGEventSource(stateID: .combinedSessionState)
        source?.userData = syntheticMarker
        let key = CGKeyCode(kVK_ANSI_V)
        guard let down = CGEvent(keyboardEventSource: source, virtualKey: key, keyDown: true),
              let up = CGEvent(keyboardEventSource: source, virtualKey: key, keyDown: false) else { return }
        down.flags = .maskCommand
        up.flags = .maskCommand
        down.setIntegerValueField(.eventSourceUserData, value: syntheticMarker)
        up.setIntegerValueField(.eventSourceUserData, value: syntheticMarker)
        down.post(tap: .cgSessionEventTap)
        up.post(tap: .cgSessionEventTap)
    }
}

enum Permissions {
    static var accessibilityGranted: Bool { AXIsProcessTrusted() }

    static func promptAccessibility() {
        let key = kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String
        _ = AXIsProcessTrustedWithOptions([key: true] as CFDictionary)
    }

    static func openAccessibilitySettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
            NSWorkspace.shared.open(url)
        }
    }

    /// Full Disk Access has no prompt and no API to ask. The user's TCC
    /// database can only be opened with it, so a successful open means granted.
    static var fullDiskAccessGranted: Bool {
        let probe = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Application Support/com.apple.TCC/TCC.db")
        guard let handle = try? FileHandle(forReadingFrom: probe) else { return false }
        try? handle.close()
        return true
    }

    static func openFullDiskAccessSettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_AllFiles") {
            NSWorkspace.shared.open(url)
        }
    }

    /// Places where reading a file makes macOS ask "Clippy wants to access…"
    /// once per folder (Desktop, Documents, Downloads, iCloud Drive, other
    /// cloud drives, external and network volumes).
    static func isPrivacyProtected(_ url: URL, home: URL = FileManager.default.homeDirectoryForCurrentUser) -> Bool {
        let path = url.standardizedFileURL.path
        if path.hasPrefix("/Volumes/") { return true }
        let roots = ["Desktop", "Documents", "Downloads", "Library/Mobile Documents", "Library/CloudStorage"]
        return roots.contains { root in
            let base = home.appendingPathComponent(root).standardizedFileURL.path
            return path == base || path.hasPrefix(base + "/")
        }
    }
}

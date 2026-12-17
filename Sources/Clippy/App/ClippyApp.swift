import SwiftUI
import AppKit

@main
struct ClippyApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @AppStorage(PrefKey.showMenuBarIcon) private var showMenuBarIcon = true

    init() {
        Prefs.registerDefaults()
        UIScale.factor = Prefs.uiSize.scale
    }

    var body: some Scene {
        MenuBarExtra("Clippy", systemImage: "list.clipboard", isInserted: $showMenuBarIcon) {
            MenuBarContent()
        }
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
        Prefs.appearance.apply()
        PreviewFiles.clearCache()
        _ = HistoryStore.shared
        ClipboardMonitor.shared.start()
        // Read text in images copied before this version, a few at a time.
        DispatchQueue.main.asyncAfter(deadline: .now() + 5) { TextRecognizer.shared.scan() }
        HotkeyManager.shared.apply()
        _ = UpdaterManager.shared

        let defaults = UserDefaults.standard
        if !defaults.bool(forKey: PrefKey.didOnboard) {
            defaults.set(true, forKey: PrefKey.didOnboard)
            SettingsWindowController.shared.show(tab: .general)
        }
    }

    /// Opening Clippy.app again (Finder, Spotlight, Launchpad) shows Settings,
    /// so it stays reachable even with the menu bar icon hidden.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        SettingsWindowController.shared.show()
        return true
    }
}

struct MenuBarContent: View {
    @ObservedObject private var store = HistoryStore.shared
    @AppStorage(PrefKey.paused) private var paused = false
    @AppStorage(PrefKey.shortcutKeyLabel) private var keyLabel = "V"
    @AppStorage(PrefKey.shortcutModifiers) private var modifiers = Prefs.defaultModifiers
    @AppStorage(PrefKey.hotkeyMode) private var hotkeyMode: HotkeyMode = .shortcut

    var body: some View {
        Button("Open Clippy   \(hotkeyMode == .commandV ? "⌘V" : KeyNames.display(modifiers: modifiers, key: keyLabel))") {
            PanelController.shared.show()
        }
        Divider()
        let recent = Array(store.items.prefix(5))
        if !recent.isEmpty {
            Section("Recent") {
                ForEach(recent) { item in
                    Button(item.menuTitle) { Paster.paste(item, plainText: false) }
                }
            }
            Divider()
        }
        Toggle("Pause Capture", isOn: $paused)
        Button("Clear History") { store.clear(keepPinned: true) }
        Divider()
        if UpdaterManager.shared.isConfigured {
            Button("Check for Updates…") { UpdaterManager.shared.checkForUpdates() }
        }
        Button("Support Clippy…") { SettingsWindowController.shared.show(tab: .support) }
        Button("Settings…") { SettingsWindowController.shared.show() }
            .keyboardShortcut(",")
        Button("Quit Clippy") { NSApp.terminate(nil) }
            .keyboardShortcut("q")
    }
}

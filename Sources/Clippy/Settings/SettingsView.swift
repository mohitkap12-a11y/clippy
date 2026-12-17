import SwiftUI
import UniformTypeIdentifiers
import Combine
import AppKit

struct SettingsView: View {
    @ObservedObject private var router = SettingsRouter.shared

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 4) {
                ForEach(SettingsTab.allCases) { tab in
                    TabButton(tab: tab, selected: router.tab == tab) { router.tab = tab }
                }
            }
            .padding(.top, 30)
            .padding(.bottom, 8)
            Divider()
            Group {
                switch router.tab {
                case .general: GeneralSettings()
                case .shortcut: ShortcutSettings()
                case .history: HistorySettings()
                case .updates: UpdatesSettings()
                case .support: SupportSettings()
                case .about: AboutSettings()
                }
            }
            .frame(width: 540)
        }
        .frame(width: 540)
    }
}

private struct TabButton: View {
    let tab: SettingsTab
    let selected: Bool
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            VStack(spacing: 4) {
                Image(systemName: tab.symbol)
                    .font(.system(size: 18, weight: .regular))
                    .frame(height: 22)
                Text(tab.title)
                    .font(.system(size: 11, weight: selected ? .semibold : .regular))
            }
            .frame(width: 72, height: 52)
            .foregroundStyle(selected ? Color.accentColor : Color.primary.opacity(0.75))
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(selected ? Color.accentColor.opacity(0.12) : (hovering ? Color.primary.opacity(0.05) : .clear))
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
    }
}

// MARK: General

private struct GeneralSettings: View {
    @AppStorage(PrefKey.showMenuBarIcon) private var showMenuBarIcon = true
    @AppStorage(PrefKey.pasteDirectly) private var pasteDirectly = true
    @AppStorage(PrefKey.popupPosition) private var popupPosition: PopupPosition = .caret
    @AppStorage(PrefKey.paused) private var paused = false
    @AppStorage(PrefKey.appearance) private var appearance: AppearanceMode = .system
    @AppStorage(PrefKey.uiSize) private var uiSize: UISize = .standard
    @AppStorage(PrefKey.copySoundEnabled) private var copySoundEnabled = true
    @AppStorage(PrefKey.copySound) private var copySound: CopySound = .pluck
    @AppStorage(PrefKey.copySoundVolume) private var copySoundVolume = 0.4
    @State private var launchAtLogin = LoginItem.isEnabled

    var body: some View {
        Form {
            Section {
                Toggle("Launch Clippy at login", isOn: $launchAtLogin)
                    .onChange(of: launchAtLogin) { _, on in LoginItem.set(on) }
                Toggle(isOn: $showMenuBarIcon) {
                    Text("Show icon in menu bar")
                    Text("When hidden, open Clippy.app again to reach Settings.")
                }
                Toggle("Pause clipboard capture", isOn: $paused)
            }
            Section("Appearance") {
                Picker("Theme", selection: $appearance) {
                    ForEach(AppearanceMode.allCases) { Text($0.title).tag($0) }
                }
                .pickerStyle(.segmented)
                .onChange(of: appearance) { _, mode in mode.apply() }
                Picker(selection: $uiSize) {
                    ForEach(UISize.allCases) { Text($0.title).tag($0) }
                } label: {
                    Text("Size")
                    Text("Text, rows and previews in the Clippy popup.")
                }
                .pickerStyle(.segmented)
                .onChange(of: uiSize) { PanelController.shared.applySize() }
            }
            Section("Sound") {
                Toggle(isOn: $copySoundEnabled) {
                    Text("Play a sound when you copy")
                    Text("A soft cue that Clippy saved it.")
                }
                Picker("Sound", selection: $copySound) {
                    ForEach(CopySound.allCases) { Text($0.title).tag($0) }
                }
                .disabled(!copySoundEnabled)
                .onChange(of: copySound) { _, sound in
                    CopySoundPlayer.shared.play(sound, volume: Float(copySoundVolume))
                }
                LabeledContent("Volume") {
                    HStack(spacing: 8) {
                        Image(systemName: "speaker.fill").foregroundStyle(.secondary)
                        Slider(value: $copySoundVolume, in: 0.05...1, onEditingChanged: { editing in
                            if !editing { CopySoundPlayer.shared.play(copySound, volume: Float(copySoundVolume)) }
                        })
                        Image(systemName: "speaker.wave.2.fill").foregroundStyle(.secondary)
                        Button {
                            CopySoundPlayer.shared.play(copySound, volume: Float(copySoundVolume))
                        } label: { Image(systemName: "play.fill") }
                        .buttonStyle(.borderless)
                        .help("Preview")
                    }
                    .frame(maxWidth: 240)
                }
                .disabled(!copySoundEnabled)
            }
            Section("Pasting") {
                Toggle(isOn: $pasteDirectly) {
                    Text("Paste straight into the active app")
                    Text("When off, choosing an item only copies it.")
                }
                Picker("Open the popup at", selection: $popupPosition) {
                    ForEach(PopupPosition.allCases) { Text($0.title).tag($0) }
                }
            }
            Section("Permissions") {
                AccessibilityRow()
                FullDiskAccessRow()
            }
        }
        .formStyle(.grouped)
        .frame(height: 720)
    }
}

struct AccessibilityRow: View {
    @State private var granted = Permissions.accessibilityGranted
    private let timer = Timer.publish(every: 1.5, on: .main, in: .common).autoconnect()

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: granted ? "checkmark.seal.fill" : "exclamationmark.triangle.fill")
                .font(.system(size: 20))
                .foregroundStyle(granted ? Color.green : Color.orange)
            VStack(alignment: .leading, spacing: 2) {
                Text("Accessibility access")
                Text(granted
                     ? "Granted. Clippy can paste for you and find your text cursor."
                     : "Needed to paste into other apps and for ⌘V mode.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            if !granted {
                Button("Grant Access…") {
                    Permissions.promptAccessibility()
                    Permissions.openAccessibilitySettings()
                }
            }
        }
        .onReceive(timer) { _ in
            let now = Permissions.accessibilityGranted
            if now != granted {
                granted = now
                HotkeyManager.shared.apply()
            }
        }
    }
}

struct FullDiskAccessRow: View {
    @State private var granted = Permissions.fullDiskAccessGranted
    private let timer = Timer.publish(every: 2, on: .main, in: .common).autoconnect()

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: granted ? "checkmark.seal.fill" : "folder.badge.questionmark")
                .font(.system(size: 20))
                .foregroundStyle(granted ? Color.green : Color.secondary)
            VStack(alignment: .leading, spacing: 2) {
                Text("Full Disk Access (optional)")
                Text(granted
                     ? "Granted. Files from any folder show real previews, with no prompts."
                     : "Grant once to see previews of files from Desktop, Documents, Downloads and iCloud Drive without a prompt for each folder. Without it, those files show their type icon and nothing asks.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer()
            if !granted {
                Button("Open Settings…") { Permissions.openFullDiskAccessSettings() }
            }
        }
        .onReceive(timer) { _ in granted = Permissions.fullDiskAccessGranted }
    }
}

// MARK: Shortcut

private struct ShortcutSettings: View {
    @AppStorage(PrefKey.hotkeyMode) private var hotkeyMode: HotkeyMode = .shortcut
    @ObservedObject private var hotkeys = HotkeyManager.shared

    var body: some View {
        Form {
            Section("Open Clippy with") {
                Picker("Open Clippy with", selection: $hotkeyMode) {
                    Text("A keyboard shortcut").tag(HotkeyMode.shortcut)
                    Text("⌘V, replacing normal paste").tag(HotkeyMode.commandV)
                }
                .pickerStyle(.radioGroup)
                .labelsHidden()
                .onChange(of: hotkeyMode) { HotkeyManager.shared.apply() }

                LabeledContent(hotkeyMode == .commandV ? "Fallback shortcut" : "Shortcut") {
                    ShortcutRecorder()
                }
            }

            if hotkeyMode == .commandV {
                Section("⌘V mode") {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Every ⌘V opens Clippy with your latest copy highlighted. Press ⌘V again or ↩ to paste it, or pick an older item.")
                        Text("Needs Accessibility access to catch ⌘V.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    LabeledContent("Status") {
                        Label(hotkeys.commandVActive ? "Active" : "Waiting for Accessibility access",
                              systemImage: hotkeys.commandVActive ? "checkmark.circle.fill" : "hourglass")
                            .foregroundStyle(hotkeys.commandVActive ? Color.green : Color.orange)
                    }
                    if !hotkeys.commandVActive { AccessibilityRow() }
                }
            }

            Section("In the popup") {
                ShortcutLine(keys: "↑ ↓", action: "Move the highlight")
                ShortcutLine(keys: "↩  or  double-click", action: "Paste")
                ShortcutLine(keys: "⇧↩", action: "Paste as plain text")
                ShortcutLine(keys: "⌘1 – ⌘9", action: "Paste item 1 to 9")
                ShortcutLine(keys: "space  or  ⌘Y", action: "Quick Look preview")
                ShortcutLine(keys: "→  ←", action: "Show or hide each item of a group")
                ShortcutLine(keys: "⌘O", action: "Open a link or file, call a number, open an address…")
                ShortcutLine(keys: "⌘T", action: "Paste as UPPERCASE, JSON, plain text and more")
                ShortcutLine(keys: "⌘D", action: "Add to a collection")
                ShortcutLine(keys: "⇥", action: "Next filter or collection")
                ShortcutLine(keys: "app:Safari  today", action: "Search one app or a time (also: yesterday, week, month)")
                ShortcutLine(keys: "⌘P", action: "Pin or unpin")
                ShortcutLine(keys: "⌘⌫", action: "Clear from Clippy (in a collection: remove from it)")
                ShortcutLine(keys: "esc", action: "Close")
            }
        }
        .formStyle(.grouped)
        .frame(height: hotkeyMode == .commandV ? 790 : 670)
    }
}

private struct ShortcutLine: View {
    let keys: String
    let action: String

    var body: some View {
        LabeledContent(action) {
            Text(keys)
                .font(.system(size: 12, weight: .medium, design: .rounded))
                .foregroundStyle(.secondary)
        }
    }
}

// MARK: History

private struct HistorySettings: View {
    @AppStorage(PrefKey.maxItems) private var maxItems = 200
    @AppStorage(PrefKey.retentionDays) private var retentionDays = 30
    @AppStorage(PrefKey.ignoreConfidential) private var ignoreConfidential = true
    @AppStorage(PrefKey.autoClearSensitive) private var autoClearSensitive = true
    @AppStorage(PrefKey.sensitiveClearMinutes) private var sensitiveClearMinutes = 5
    @AppStorage(PrefKey.findTextInImages) private var findTextInImages = true
    @ObservedObject private var store = HistoryStore.shared
    @State private var confirmClear = false

    var body: some View {
        Form {
            Section("Keep") {
                Picker("Up to", selection: $maxItems) {
                    ForEach([50, 100, 200, 500, 1000], id: \.self) { Text("\($0) items").tag($0) }
                }
                Picker("Clear items older than", selection: $retentionDays) {
                    Text("1 day").tag(1)
                    Text("1 week").tag(7)
                    Text("1 month").tag(30)
                    Text("3 months").tag(90)
                    Text("Never").tag(0)
                }
                Toggle(isOn: $ignoreConfidential) {
                    Text("Skip passwords and other confidential copies")
                    Text("Respects the markers password managers set.")
                }
            }
            .onChange(of: maxItems) { store.trim() }
            .onChange(of: retentionDays) { store.trim() }

            Section {
                Toggle(isOn: $autoClearSensitive) {
                    Text("Clear one-time codes, card numbers and keys")
                    Text("Codes like 482913, card numbers and API keys or tokens leave Clippy after a while. Pin one to keep it.")
                }
                .onChange(of: autoClearSensitive) { _, on in if !on { store.cancelExpiries() } }
                Picker("Clear them after", selection: $sensitiveClearMinutes) {
                    Text("1 minute").tag(1)
                    Text("5 minutes").tag(5)
                    Text("15 minutes").tag(15)
                    Text("1 hour").tag(60)
                }
                .disabled(!autoClearSensitive)
                Toggle(isOn: $findTextInImages) {
                    Text("Find text in images")
                    Text("Search screenshots by the words in them, and copy their text. Read on this Mac; nothing is sent.")
                }
                .onChange(of: findTextInImages) { _, on in
                    if on { TextRecognizer.shared.scan() } else { store.clearRecognizedText() }
                }
            } header: {
                Text("Privacy and search")
            }

            IgnoredAppsSection()

            Section {
                LabeledContent("Items", value: itemsSummary)
                LabeledContent("Disk use", value: ByteCountFormatter.string(fromByteCount: Int64(store.totalBytes), countStyle: .file))
                HStack {
                    Text("Pinned items and items in a collection are never cleared automatically. Clearing only removes items from Clippy, never the original files.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Spacer()
                    Button("Clear History…", role: .destructive) { confirmClear = true }
                }
            }
        }
        .formStyle(.grouped)
        .frame(height: 680)
        .confirmationDialog("Clear clipboard history?", isPresented: $confirmClear) {
            Button("Keep Pinned Items and Collections", role: .destructive) { store.clear(keepPinned: true) }
            Button("Clear Everything", role: .destructive) { store.clear(keepPinned: false) }
        } message: {
            Text("Items are removed from Clippy only. Your files, images and documents stay where they are. This can’t be undone.")
        }
    }
}

private extension HistorySettings {
    var itemsSummary: String {
        let pinned = store.items.filter(\.pinned).count
        let collected = store.items.filter(\.isCollected).count
        var parts = ["\(pinned) pinned"]
        if collected > 0 { parts.append("\(collected) in collections") }
        return "\(store.items.count) (\(parts.joined(separator: ", ")))"
    }
}

/// Settings → History → Ignored apps: copies made in these apps are never saved.
private struct IgnoredAppsSection: View {
    @State private var apps = IgnoredApps.all
    @State private var running: [IgnoredApp] = []

    var body: some View {
        Section {
            ForEach(apps) { app in
                HStack(spacing: 8) {
                    if let icon = AppIconCache.icon(for: app.bundleID) {
                        Image(nsImage: icon).resizable().frame(width: 18, height: 18)
                    } else {
                        Image(systemName: "app.dashed")
                            .frame(width: 18, height: 18)
                            .foregroundStyle(.secondary)
                    }
                    Text(app.name)
                    if AppIconCache.icon(for: app.bundleID) == nil {
                        Text("Not installed").font(.caption).foregroundStyle(.tertiary)
                    }
                    Spacer()
                    Button {
                        IgnoredApps.remove(app.bundleID)
                    } label: {
                        Image(systemName: "minus.circle.fill").foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain)
                    .help("Stop ignoring \(app.name)")
                }
            }
            HStack {
                Menu("Add App…") {
                    if !running.isEmpty {
                        Section("Open now") {
                            ForEach(running) { app in
                                Button(app.name) { IgnoredApps.add(app) }
                            }
                        }
                    }
                    Button("Choose from Applications…", action: chooseApp)
                }
                .fixedSize()
                Spacer()
                Button("Restore Defaults") { IgnoredApps.resetToPresets() }
                    .controlSize(.small)
            }
        } header: {
            Text("Ignored apps")
        } footer: {
            Text("Copies made in these apps are never saved and make no sound. Password managers and Keychain Access are on the list to start with.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .onAppear { refresh() }
        .onReceive(NotificationCenter.default.publisher(for: IgnoredApps.didChange)) { _ in refresh() }
        .onReceive(NSWorkspace.shared.notificationCenter.publisher(for: NSWorkspace.didLaunchApplicationNotification)) { _ in refresh() }
        .onReceive(NSWorkspace.shared.notificationCenter.publisher(for: NSWorkspace.didTerminateApplicationNotification)) { _ in refresh() }
    }

    private func refresh() {
        apps = IgnoredApps.all
        running = IgnoredApps.runningCandidates()
    }

    private func chooseApp() {
        let panel = NSOpenPanel()
        panel.title = "Choose an app to ignore"
        panel.prompt = "Ignore"
        panel.directoryURL = URL(fileURLWithPath: "/Applications")
        panel.allowedContentTypes = [.application]
        panel.allowsMultipleSelection = true
        panel.canChooseDirectories = false
        guard panel.runModal() == .OK else { return }
        panel.urls.compactMap(IgnoredApps.app(at:)).forEach(IgnoredApps.add)
    }
}

// MARK: About

private struct AboutSettings: View {
    private var version: String {
        let v = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "dev"
        let b = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? ""
        return b.isEmpty ? v : "\(v) (\(b))"
    }

    var body: some View {
        VStack(spacing: 10) {
            Image(nsImage: NSApp.applicationIconImage)
                .resizable()
                .frame(width: 88, height: 88)
            Text("Clippy")
                .font(.system(size: 22, weight: .bold))
            Text("Version \(version)")
                .foregroundStyle(.secondary)
            Text("Clipboard history for your Mac. Everything stays on this Mac.")
                .multilineTextAlignment(.center)
                .foregroundStyle(.secondary)
                .frame(maxWidth: 320)
            Link("Visit the website", destination: URL(string: "https://mohitkap12-a11y.github.io/clippy/")!)
                .padding(.top, 4)
        }
        .padding(32)
        .frame(maxWidth: .infinity)
        .frame(height: 300)
    }
}

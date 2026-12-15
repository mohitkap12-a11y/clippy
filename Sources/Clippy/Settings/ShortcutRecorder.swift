import SwiftUI
import AppKit
import Carbon.HIToolbox

/// Click, then press the new combination. It must include ⌘, ⌃ or ⌥. Esc cancels.
struct ShortcutRecorder: View {
    @AppStorage(PrefKey.shortcutKeyCode) private var keyCode = Prefs.defaultKeyCode
    @AppStorage(PrefKey.shortcutModifiers) private var modifiers = Prefs.defaultModifiers
    @AppStorage(PrefKey.shortcutKeyLabel) private var keyLabel = "V"
    @State private var recording = false
    @State private var monitor: Any?

    private var isDefault: Bool { keyCode == Prefs.defaultKeyCode && modifiers == Prefs.defaultModifiers }

    var body: some View {
        HStack(spacing: 8) {
            Button(action: { recording ? stop() : start() }) {
                Text(recording ? "Press keys…" : KeyNames.display(modifiers: modifiers, key: keyLabel))
                    .font(.system(size: 13, weight: .medium, design: .rounded))
                    .frame(minWidth: 110)
            }
            .buttonStyle(.bordered)
            .tint(recording ? Color.accentColor : nil)

            if !recording && !isDefault {
                Button("Reset") {
                    keyCode = Prefs.defaultKeyCode
                    modifiers = Prefs.defaultModifiers
                    keyLabel = "V"
                    HotkeyManager.shared.apply()
                }
                .buttonStyle(.link)
            }
        }
        .onDisappear { if recording { stop() } }
    }

    private func start() {
        recording = true
        HotkeyManager.shared.suspendShortcut()
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            if event.keyCode == UInt16(kVK_Escape) {
                stop()
                return nil
            }
            let carbon = KeyNames.carbonModifiers(event.modifierFlags)
            guard carbon & (cmdKey | controlKey | optionKey) != 0 else {
                NSSound.beep()
                return nil
            }
            keyCode = Int(event.keyCode)
            modifiers = carbon
            keyLabel = KeyNames.label(for: event)
            stop()
            return nil
        }
    }

    private func stop() {
        recording = false
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
        HotkeyManager.shared.apply()
    }
}

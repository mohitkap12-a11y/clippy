import AppKit
import Combine

final class HotkeyManager: ObservableObject {
    static let shared = HotkeyManager()

    /// True while ⌘V mode is on and its event tap is running.
    @Published private(set) var commandVActive = false
    private var retryTimer: Timer?

    func apply() {
        HotKeyCenter.shared.onPress = { PanelController.shared.toggle() }
        CommandVInterceptor.shared.onCommandV = { PanelController.shared.handleCommandV() }

        // The custom shortcut stays registered in both modes, as a fallback.
        HotKeyCenter.shared.register(keyCode: Prefs.shortcutKeyCode, modifiers: Prefs.shortcutModifiers)

        switch Prefs.hotkeyMode {
        case .shortcut:
            CommandVInterceptor.shared.stop()
            commandVActive = false
            stopRetry()
        case .commandV:
            commandVActive = CommandVInterceptor.shared.start()
            if commandVActive {
                stopRetry()
            } else {
                Permissions.promptAccessibility()
                startRetry()
            }
        }
    }

    /// Used while the shortcut recorder listens, so the old combo does not fire.
    func suspendShortcut() {
        HotKeyCenter.shared.unregister()
    }

    private func startRetry() {
        guard retryTimer == nil else { return }
        retryTimer = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] _ in
            guard Permissions.accessibilityGranted else { return }
            self?.apply()
        }
    }

    private func stopRetry() {
        retryTimer?.invalidate()
        retryTimer = nil
    }
}

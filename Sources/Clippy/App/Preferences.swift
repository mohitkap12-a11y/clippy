import Foundation
import AppKit
import Carbon.HIToolbox

enum PrefKey {
    static let maxItems = "maxItems"
    static let retentionDays = "retentionDays"
    static let hotkeyMode = "hotkeyMode"
    static let shortcutKeyCode = "shortcutKeyCode"
    static let shortcutModifiers = "shortcutModifiers"
    static let shortcutKeyLabel = "shortcutKeyLabel"
    static let showMenuBarIcon = "showMenuBarIcon"
    static let pasteDirectly = "pasteDirectly"
    static let popupPosition = "popupPosition"
    static let paused = "paused"
    static let ignoreConfidential = "ignoreConfidential"
    static let ignoredApps = "ignoredApps"
    static let didOnboard = "didOnboard"
    static let appearance = "appearance"
    static let copySoundEnabled = "copySoundEnabled"
    static let copySound = "copySound"
    static let copySoundVolume = "copySoundVolume"
}

enum HotkeyMode: String, CaseIterable, Identifiable {
    case shortcut
    case commandV
    var id: String { rawValue }
}

enum AppearanceMode: String, CaseIterable, Identifiable {
    case system, light, dark
    var id: String { rawValue }
    var title: String {
        switch self {
        case .system: return "System"
        case .light: return "Light"
        case .dark: return "Dark"
        }
    }

    /// Applies to every Clippy window: the popup and Settings.
    /// `nil` follows the macOS setting, including automatic switching.
    func apply() {
        switch self {
        case .system: NSApp.appearance = nil
        case .light: NSApp.appearance = NSAppearance(named: .aqua)
        case .dark: NSApp.appearance = NSAppearance(named: .darkAqua)
        }
    }
}

enum PopupPosition: String, CaseIterable, Identifiable {
    case caret, mouse, center
    var id: String { rawValue }
    var title: String {
        switch self {
        case .caret: return "Text cursor"
        case .mouse: return "Mouse pointer"
        case .center: return "Centre of screen"
        }
    }
}

enum Prefs {
    static let defaultKeyCode = kVK_ANSI_V
    static let defaultModifiers = cmdKey | shiftKey

    private static var d: UserDefaults { .standard }

    static func registerDefaults() {
        d.register(defaults: [
            PrefKey.maxItems: 200,
            PrefKey.retentionDays: 30,
            PrefKey.hotkeyMode: HotkeyMode.shortcut.rawValue,
            PrefKey.shortcutKeyCode: defaultKeyCode,
            PrefKey.shortcutModifiers: defaultModifiers,
            PrefKey.shortcutKeyLabel: "V",
            PrefKey.showMenuBarIcon: true,
            PrefKey.pasteDirectly: true,
            PrefKey.popupPosition: PopupPosition.caret.rawValue,
            PrefKey.paused: false,
            PrefKey.ignoreConfidential: true,
            PrefKey.appearance: AppearanceMode.system.rawValue,
            PrefKey.copySoundEnabled: true,
            PrefKey.copySound: CopySound.pluck.rawValue,
            PrefKey.copySoundVolume: 0.4,
        ])
    }

    static var maxItems: Int { max(10, d.integer(forKey: PrefKey.maxItems)) }
    static var retentionDays: Int { d.integer(forKey: PrefKey.retentionDays) }
    static var hotkeyMode: HotkeyMode { HotkeyMode(rawValue: d.string(forKey: PrefKey.hotkeyMode) ?? "") ?? .shortcut }
    static var shortcutKeyCode: UInt32 { UInt32(d.integer(forKey: PrefKey.shortcutKeyCode)) }
    static var shortcutModifiers: UInt32 { UInt32(d.integer(forKey: PrefKey.shortcutModifiers)) }
    static var shortcutKeyLabel: String { d.string(forKey: PrefKey.shortcutKeyLabel) ?? "V" }
    static var pasteDirectly: Bool { d.bool(forKey: PrefKey.pasteDirectly) }
    static var popupPosition: PopupPosition { PopupPosition(rawValue: d.string(forKey: PrefKey.popupPosition) ?? "") ?? .caret }
    static var paused: Bool { d.bool(forKey: PrefKey.paused) }
    static var appearance: AppearanceMode { AppearanceMode(rawValue: d.string(forKey: PrefKey.appearance) ?? "") ?? .system }
    static var ignoreConfidential: Bool { d.bool(forKey: PrefKey.ignoreConfidential) }
    static var copySoundEnabled: Bool { d.bool(forKey: PrefKey.copySoundEnabled) }
    static var copySound: CopySound { CopySound(rawValue: d.string(forKey: PrefKey.copySound) ?? "") ?? .pluck }
    static var copySoundVolume: Float { d.float(forKey: PrefKey.copySoundVolume) }

    static var shortcutDisplay: String {
        KeyNames.display(modifiers: Int(shortcutModifiers), key: shortcutKeyLabel)
    }
}

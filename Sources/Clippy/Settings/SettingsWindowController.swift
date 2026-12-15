import AppKit
import SwiftUI
import Combine
import ServiceManagement

enum SettingsTab: String, CaseIterable, Identifiable {
    case general, shortcut, history, updates, support, about
    var id: String { rawValue }

    var title: String {
        switch self {
        case .general: return "General"
        case .shortcut: return "Shortcut"
        case .history: return "History"
        case .updates: return "Updates"
        case .support: return "Support"
        case .about: return "About"
        }
    }

    var symbol: String {
        switch self {
        case .general: return "gearshape"
        case .shortcut: return "command"
        case .history: return "clock.arrow.circlepath"
        case .updates: return "arrow.down.circle"
        case .support: return "heart"
        case .about: return "info.circle"
        }
    }
}

final class SettingsRouter: ObservableObject {
    static let shared = SettingsRouter()
    @Published var tab: SettingsTab = .general
}

final class SettingsWindowController: NSObject, NSWindowDelegate {
    static let shared = SettingsWindowController()
    private var window: NSWindow?

    var isVisible: Bool { window?.isVisible ?? false }

    func show(tab: SettingsTab? = nil) {
        PanelController.shared.hide()
        if let tab { SettingsRouter.shared.tab = tab }

        if window == nil {
            let host = NSHostingController(rootView: SettingsView())
            host.sizingOptions = [.preferredContentSize]
            let w = NSWindow(contentViewController: host)
            w.title = "Clippy Settings"
            w.styleMask = [.titled, .closable, .fullSizeContentView]
            w.titlebarAppearsTransparent = true
            w.isReleasedWhenClosed = false
            w.delegate = self
            w.center()
            window = w
        }
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)
    }
}

enum LoginItem {
    static var isEnabled: Bool { SMAppService.mainApp.status == .enabled }

    static func set(_ enabled: Bool) {
        do {
            if enabled {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
        } catch {
            NSLog("Clippy: login item change failed: \(error.localizedDescription)")
        }
    }
}

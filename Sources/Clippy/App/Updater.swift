import AppKit
import Combine
import Sparkle

/// Sparkle auto-updates. The feed is the website's appcast.xml; every update
/// is checked against the EdDSA public key baked into Info.plist at build time.
/// Builds made without a key (local debug builds) keep the updater switched off.
final class UpdaterManager: ObservableObject {
    static let shared = UpdaterManager()

    @Published private(set) var canCheckForUpdates = false
    let isConfigured: Bool
    private let controller: SPUStandardUpdaterController

    private init() {
        let info = Bundle.main.infoDictionary ?? [:]
        let key = (info["SUPublicEDKey"] as? String ?? "").trimmingCharacters(in: .whitespaces)
        let feed = info["SUFeedURL"] as? String ?? ""
        isConfigured = !key.isEmpty && !key.hasPrefix("__") && !feed.isEmpty

        controller = SPUStandardUpdaterController(startingUpdater: false, updaterDelegate: nil, userDriverDelegate: nil)
        guard isConfigured else { return }
        controller.startUpdater()
        controller.updater.publisher(for: \.canCheckForUpdates)
            .receive(on: RunLoop.main)
            .assign(to: &$canCheckForUpdates)
    }

    func checkForUpdates() {
        guard isConfigured else { return }
        NSApp.activate(ignoringOtherApps: true)
        controller.checkForUpdates(nil)
    }

    // Sparkle keeps these two choices in the app's user defaults under the
    // keys below. Builds without the updater read and write the same keys, so
    // the Settings toggles always work and carry over to a release build.
    static let checksKey = "SUEnableAutomaticChecks"
    static let downloadsKey = "SUAutomaticallyUpdate"

    var automaticallyChecks: Bool {
        get {
            if isConfigured { return controller.updater.automaticallyChecksForUpdates }
            return Self.storedBool(Self.checksKey, default: true)
        }
        set {
            if isConfigured { controller.updater.automaticallyChecksForUpdates = newValue }
            else { UserDefaults.standard.set(newValue, forKey: Self.checksKey) }
            objectWillChange.send()
        }
    }

    var automaticallyDownloads: Bool {
        get {
            if isConfigured { return controller.updater.automaticallyDownloadsUpdates }
            return Self.storedBool(Self.downloadsKey, default: false)
        }
        set {
            if isConfigured { controller.updater.automaticallyDownloadsUpdates = newValue }
            else { UserDefaults.standard.set(newValue, forKey: Self.downloadsKey) }
            objectWillChange.send()
        }
    }

    var lastCheck: Date? { isConfigured ? controller.updater.lastUpdateCheckDate : nil }

    static var currentVersion: String {
        Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "dev"
    }

    static var currentBuild: String {
        Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? ""
    }

    /// User defaults first, then Info.plist, then the fallback.
    static func storedBool(_ key: String, default fallback: Bool, defaults: UserDefaults = .standard) -> Bool {
        if let v = defaults.object(forKey: key) as? Bool { return v }
        if let v = Bundle.main.infoDictionary?[key] as? Bool { return v }
        return fallback
    }
}

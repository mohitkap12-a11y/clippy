import AppKit

/// An app whose copies Clippy never saves (and never plays the copy sound for).
struct IgnoredApp: Codable, Hashable, Identifiable {
    let bundleID: String
    let name: String
    var id: String { bundleID }
}

/// The ignore list lives in UserDefaults. Until the user changes it, it is
/// the preset list of password managers and Keychain Access.
enum IgnoredApps {
    static let presets: [IgnoredApp] = [
        IgnoredApp(bundleID: "com.1password.1password", name: "1Password"),
        IgnoredApp(bundleID: "com.agilebits.onepassword7", name: "1Password 7"),
        IgnoredApp(bundleID: "com.bitwarden.desktop", name: "Bitwarden"),
        IgnoredApp(bundleID: "com.lastpass.LastPass", name: "LastPass"),
        IgnoredApp(bundleID: "org.keepassxc.keepassxc", name: "KeePassXC"),
        IgnoredApp(bundleID: "in.sinew.Enpass-Desktop", name: "Enpass"),
        IgnoredApp(bundleID: "com.apple.Passwords", name: "Passwords"),
        IgnoredApp(bundleID: "com.apple.keychainaccess", name: "Keychain Access"),
    ]

    static var defaults: UserDefaults = .standard

    static var all: [IgnoredApp] {
        get {
            guard let data = defaults.data(forKey: PrefKey.ignoredApps),
                  let list = try? JSONDecoder().decode([IgnoredApp].self, from: data) else { return presets }
            return list
        }
        set {
            defaults.set(try? JSONEncoder().encode(newValue), forKey: PrefKey.ignoredApps)
            NotificationCenter.default.post(name: didChange, object: nil)
        }
    }

    static let didChange = Notification.Name("ClippyIgnoredAppsDidChange")

    static func contains(_ bundleID: String?) -> Bool {
        guard let bundleID else { return false }
        return all.contains { $0.bundleID.caseInsensitiveCompare(bundleID) == .orderedSame }
    }

    static func add(_ app: IgnoredApp) {
        guard !contains(app.bundleID) else { return }
        all = (all + [app]).sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    static func remove(_ bundleID: String) {
        all = all.filter { $0.bundleID != bundleID }
    }

    static func resetToPresets() {
        defaults.removeObject(forKey: PrefKey.ignoredApps)
        NotificationCenter.default.post(name: didChange, object: nil)
    }

    /// Reads the name and bundle ID of an app chosen in Finder.
    static func app(at url: URL) -> IgnoredApp? {
        guard let bundle = Bundle(url: url), let id = bundle.bundleIdentifier else { return nil }
        let name = (bundle.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String)
            ?? (bundle.object(forInfoDictionaryKey: "CFBundleName") as? String)
            ?? url.deletingPathExtension().lastPathComponent
        return IgnoredApp(bundleID: id, name: name)
    }

    /// Apps with a Dock icon that are running now and aren't on the list yet.
    static func runningCandidates() -> [IgnoredApp] {
        let me = Bundle.main.bundleIdentifier
        var seen = Set<String>()
        return NSWorkspace.shared.runningApplications
            .filter { $0.activationPolicy == .regular }
            .compactMap { app -> IgnoredApp? in
                guard let id = app.bundleIdentifier, id != me, !contains(id), seen.insert(id).inserted else { return nil }
                return IgnoredApp(bundleID: id, name: app.localizedName ?? id)
            }
            .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }
}

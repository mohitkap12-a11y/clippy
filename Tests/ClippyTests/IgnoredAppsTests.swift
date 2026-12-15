import XCTest
@testable import Clippy

final class IgnoredAppsTests: XCTestCase {
    private var suite: String!
    private var saved: UserDefaults!

    override func setUp() {
        suite = "ClippyTests-\(UUID().uuidString)"
        saved = IgnoredApps.defaults
        IgnoredApps.defaults = UserDefaults(suiteName: suite)!
    }

    override func tearDown() {
        IgnoredApps.defaults.removePersistentDomain(forName: suite)
        IgnoredApps.defaults = saved
    }

    func testStartsWithPasswordManagersAndKeychain() {
        XCTAssertEqual(IgnoredApps.all, IgnoredApps.presets)
        XCTAssertTrue(IgnoredApps.contains("com.1password.1password"))
        XCTAssertTrue(IgnoredApps.contains("com.bitwarden.desktop"))
        XCTAssertTrue(IgnoredApps.contains("com.apple.keychainaccess"))
        XCTAssertTrue(IgnoredApps.contains("COM.APPLE.KEYCHAINACCESS"))
        XCTAssertFalse(IgnoredApps.contains("com.apple.TextEdit"))
        XCTAssertFalse(IgnoredApps.contains(nil))
    }

    func testAddRemoveAndRestore() {
        IgnoredApps.add(IgnoredApp(bundleID: "com.example.vault", name: "Vault"))
        IgnoredApps.add(IgnoredApp(bundleID: "com.example.vault", name: "Vault"))
        XCTAssertEqual(IgnoredApps.all.filter { $0.bundleID == "com.example.vault" }.count, 1)
        XCTAssertTrue(IgnoredApps.contains("com.example.vault"))

        IgnoredApps.remove("com.apple.keychainaccess")
        XCTAssertFalse(IgnoredApps.contains("com.apple.keychainaccess"))

        IgnoredApps.resetToPresets()
        XCTAssertEqual(IgnoredApps.all, IgnoredApps.presets)
    }

    func testEmptyListStaysEmpty() {
        IgnoredApps.presets.forEach { IgnoredApps.remove($0.bundleID) }
        XCTAssertTrue(IgnoredApps.all.isEmpty)
    }
}

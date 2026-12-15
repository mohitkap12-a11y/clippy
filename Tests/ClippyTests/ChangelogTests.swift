import XCTest
@testable import Clippy

final class ChangelogTests: XCTestCase {
    func testParsesVersionsGroupsAndBullets() {
        let md = """
        # Changelog

        Intro text that is not part of a release.

        ## 1.1.0 - 2027-01-10

        A short note.

        ### New
        - Updates tab with **What's New**.
        - Second item.
        ### Fixed
        * Preview stays open.

        ## [v1.0.0]
        - First release.

        ## 0.9.0
        """
        let releases = Changelog.parse(md)
        XCTAssertEqual(releases.map(\.version), ["1.1.0", "1.0.0"])   // empty 0.9.0 dropped

        let latest = releases[0]
        XCTAssertEqual(latest.date, "2027-01-10")
        XCTAssertEqual(latest.notes, ["A short note."])
        XCTAssertEqual(latest.groups.map(\.title), ["New", "Fixed"])
        XCTAssertEqual(latest.groups[0].items, ["Updates tab with **What's New**.", "Second item."])
        XCTAssertEqual(latest.groups[1].items, ["Preview stays open."])

        let first = releases[1]
        XCTAssertNil(first.date)
        XCTAssertEqual(first.groups.map(\.title), ["What's New"])
        XCTAssertEqual(first.groups[0].items, ["First release."])
    }

    func testRepoChangelogParses() throws {
        let url = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("CHANGELOG.md")
        let releases = Changelog.parse(try String(contentsOf: url, encoding: .utf8))
        XCTAssertFalse(releases.isEmpty)
        XCTAssertTrue(releases.allSatisfy { !$0.groups.isEmpty })
    }

    func testInlineMarkdown() {
        let text = Changelog.attributed("Press **Space** or `⌘Y`")
        XCTAssertEqual(String(text.characters), "Press Space or ⌘Y")
    }

    func testStoredUpdatePreferenceFallsBack() {
        let defaults = UserDefaults(suiteName: "clippy-tests-\(UUID().uuidString)")!
        XCTAssertTrue(UpdaterManager.storedBool("NoSuchKey", default: true, defaults: defaults))
        defaults.set(false, forKey: "NoSuchKey")
        XCTAssertFalse(UpdaterManager.storedBool("NoSuchKey", default: true, defaults: defaults))
    }
}

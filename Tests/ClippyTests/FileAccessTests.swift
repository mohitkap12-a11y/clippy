import AppKit
import XCTest
@testable import Clippy

final class FileAccessTests: XCTestCase {
    private let home = URL(fileURLWithPath: "/Users/test", isDirectory: true)

    func testProtectedFolders() {
        let yes = ["/Users/test/Downloads/a.png", "/Users/test/Documents/x/report.pdf", "/Users/test/Desktop",
                   "/Users/test/Library/Mobile Documents/com~apple~CloudDocs/a.txt",
                   "/Users/test/Library/CloudStorage/Dropbox/b.jpg", "/Volumes/USB/c.mov"]
        let no = ["/Users/test/Pictures/a.png", "/Users/test/DownloadsOld/a.png", "/tmp/a.png",
                  "/Users/test/Library/Application Support/x"]
        for p in yes { XCTAssertTrue(Permissions.isPrivacyProtected(URL(fileURLWithPath: p), home: home), p) }
        for p in no { XCTAssertFalse(Permissions.isPrivacyProtected(URL(fileURLWithPath: p), home: home), p) }
    }

    func testProtectedFileGetsTypeIconWithoutReadingIt() {
        // The file does not exist: the icon must come from the name alone.
        let url = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Downloads/clippy-missing-\(UUID().uuidString).png")
        let img = ClipCapture.fileThumbnail(url, canReadProtected: false)
        XCTAssertGreaterThan(img.size.width, 0)
    }
}

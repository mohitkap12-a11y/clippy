import AppKit
import XCTest
@testable import Clippy

final class PasterTests: ClippyTestCase {
    func testCopyRestoresEveryRepresentation() throws {
        let store = makeStore()
        pasteboard.clearContents()
        let item = NSPasteboardItem()
        item.setString("<b>Hi</b>", forType: .html)
        item.setString("Hi", forType: .string)
        pasteboard.writeObjects([item])
        store.add(try XCTUnwrap(ClipCapture.capture(pasteboard, ignoreConfidential: true)))

        pasteboard.clearContents()
        Paster.copy(store.items[0], plainText: false, to: pasteboard, store: store)
        XCTAssertEqual(pasteboard.string(forType: .string), "Hi")
        XCTAssertEqual(pasteboard.string(forType: .html), "<b>Hi</b>")
    }

    func testPlainTextCopyDropsFormatting() throws {
        let store = makeStore()
        pasteboard.clearContents()
        let item = NSPasteboardItem()
        item.setString("<b>Hi</b>", forType: .html)
        item.setString("Hi", forType: .string)
        pasteboard.writeObjects([item])
        store.add(try XCTUnwrap(ClipCapture.capture(pasteboard, ignoreConfidential: true)))

        Paster.copy(store.items[0], plainText: true, to: pasteboard, store: store)
        XCTAssertEqual(pasteboard.string(forType: .string), "Hi")
        XCTAssertNil(pasteboard.data(forType: .html))
    }

    func testCopyRestoresMultipleFiles() throws {
        let store = makeStore()
        let a = tempDir.appendingPathComponent("a.txt")
        let b = tempDir.appendingPathComponent("b.txt")
        try Data().write(to: a)
        try Data().write(to: b)
        pasteboard.clearContents()
        pasteboard.writeObjects([a as NSURL, b as NSURL])
        store.add(try XCTUnwrap(ClipCapture.capture(pasteboard, ignoreConfidential: true)))

        pasteboard.clearContents()
        Paster.copy(store.items[0], plainText: false, to: pasteboard, store: store)
        let urls = pasteboard.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL]
        XCTAssertEqual(urls?.map(\.lastPathComponent), ["a.txt", "b.txt"])
    }
}

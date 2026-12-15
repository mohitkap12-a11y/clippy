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

    func testCopyOneFileOutOfAGroup() throws {
        let store = makeStore()
        let urls = try ["a.txt", "b.txt", "c.txt"].map { name -> URL in
            let url = tempDir.appendingPathComponent(name)
            try Data().write(to: url)
            return url
        }
        pasteboard.clearContents()
        pasteboard.writeObjects(urls.map { $0 as NSURL })
        store.add(try XCTUnwrap(ClipCapture.capture(pasteboard, ignoreConfidential: true)))
        let item = store.items[0]
        XCTAssertTrue(item.isGroup)
        XCTAssertEqual(item.childCount, 3)

        Paster.copy(item, child: 1, plainText: false, to: pasteboard, store: store)
        let copied = pasteboard.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL]
        XCTAssertEqual(copied?.map(\.lastPathComponent), ["b.txt"])

        Paster.copy(item, child: 2, plainText: true, to: pasteboard, store: store)
        XCTAssertEqual(pasteboard.string(forType: .string), urls[2].path)
    }

    func testCopyOneImageOutOfAGroup() throws {
        let store = makeStore()
        pasteboard.clearContents()
        let items: [NSPasteboardItem] = [(30, 20), (40, 10)].map { w, h in
            let item = NSPasteboardItem()
            item.setData(pngData(width: w, height: h), forType: .png)
            return item
        }
        pasteboard.writeObjects(items)
        store.add(try XCTUnwrap(ClipCapture.capture(pasteboard, ignoreConfidential: true)))

        Paster.copy(store.items[0], child: 1, plainText: false, to: pasteboard, store: store)
        XCTAssertEqual(pasteboard.pasteboardItems?.count, 1)
        let image = try XCTUnwrap(NSImage(pasteboard: pasteboard))
        XCTAssertEqual(image.representations.first?.pixelsWide, 40)
    }

    func testOpenURLs() {
        let link = ClipItem(
            id: UUID(), date: Date(), kind: .link, title: "https://example.com", detail: nil,
            plainText: "https://example.com", sourceBundleID: nil, sourceName: nil, pinned: false,
            hash: "h", entries: [], byteCount: 0, hasThumbnail: false
        )
        XCTAssertEqual(link.openURLs().map(\.absoluteString), ["https://example.com"])
        XCTAssertTrue(link.isOpenable)

        let files = ClipItem(
            id: UUID(), date: Date(), kind: .file, title: "2 files", detail: nil,
            plainText: "/tmp/a.txt\n/tmp/b.txt", sourceBundleID: nil, sourceName: nil, pinned: false,
            hash: "h", entries: [], byteCount: 0, hasThumbnail: false, childTitles: ["a.txt", "b.txt"]
        )
        XCTAssertEqual(files.openURLs().map(\.path), ["/tmp/a.txt", "/tmp/b.txt"])
        XCTAssertEqual(files.openURLs(child: 1).map(\.path), ["/tmp/b.txt"])
    }
}

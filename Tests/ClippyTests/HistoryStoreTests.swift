import AppKit
import XCTest
@testable import Clippy

final class HistoryStoreTests: ClippyTestCase {
    func testAddInsertsNewestFirst() throws {
        let store = makeStore()
        store.add(try captureText("one"))
        store.add(try captureText("two"))
        XCTAssertEqual(store.items.map(\.title), ["two", "one"])
    }

    func testCopyingTheSameThingAgainMovesItToTheTop() throws {
        let store = makeStore()
        store.add(try captureText("one"))
        store.add(try captureText("two"))
        store.add(try captureText("one"))
        XCTAssertEqual(store.items.map(\.title), ["one", "two"])
    }

    func testHistorySurvivesRelaunch() throws {
        let store = makeStore()
        store.add(try captureText("kept"))
        store.togglePin(store.items[0])

        let reloaded = makeStore()
        XCTAssertEqual(reloaded.items.count, 1)
        XCTAssertEqual(reloaded.items[0].title, "kept")
        XCTAssertTrue(reloaded.items[0].pinned)
    }

    func testRawDataRoundTrips() throws {
        let store = makeStore()
        store.add(try captureText("round trip"))
        let entries = store.entries(for: store.items[0])
        let string = entries.flatMap { $0 }.first { $0.0 == .string }
        XCTAssertEqual(string.map { String(decoding: $0.1, as: UTF8.self) }, "round trip")
    }

    func testImageThumbnailIsStored() throws {
        let store = makeStore()
        pasteboard.clearContents()
        pasteboard.setData(pngData(width: 300, height: 200), forType: .png)
        store.add(try XCTUnwrap(ClipCapture.capture(pasteboard, ignoreConfidential: true)))
        let item = store.items[0]
        XCTAssertTrue(item.hasThumbnail)
        let thumb = try XCTUnwrap(store.thumbnail(for: item))
        XCTAssertLessThanOrEqual(max(thumb.size.width, thumb.size.height), 160)
    }

    func testItemLimitKeepsNewestAndAllPins() throws {
        let store = makeStore(maxItems: 3)
        store.add(try captureText("pinned"))
        store.togglePin(store.items[0])
        for i in 1...5 { store.add(try captureText("item \(i)")) }

        XCTAssertEqual(store.items.filter { !$0.pinned }.map(\.title), ["item 5", "item 4", "item 3"])
        XCTAssertTrue(store.items.contains { $0.title == "pinned" && $0.pinned })
    }

    func testAgeLimitRemovesOldUnpinnedItems() throws {
        let store = makeStore(retentionDays: 7)
        store.add(try captureText("old"))
        store.add(try captureText("old but pinned"))
        store.togglePin(store.items[0])

        store.trim(now: Date().addingTimeInterval(8 * 86_400))
        XCTAssertEqual(store.items.map(\.title), ["old but pinned"])
    }

    func testZeroRetentionKeepsEverything() throws {
        let store = makeStore(retentionDays: 0)
        store.add(try captureText("forever"))
        store.trim(now: Date().addingTimeInterval(10_000 * 86_400))
        XCTAssertEqual(store.items.count, 1)
    }

    func testDeleteRemovesItemAndFiles() throws {
        let store = makeStore()
        store.add(try captureText("gone"))
        let item = store.items[0]
        let folder = tempDir.appendingPathComponent("Blobs/\(item.id.uuidString)")
        XCTAssertTrue(FileManager.default.fileExists(atPath: folder.path))

        store.delete(item)
        XCTAssertTrue(store.items.isEmpty)
        XCTAssertFalse(FileManager.default.fileExists(atPath: folder.path))
        XCTAssertTrue(makeStore().items.isEmpty)
    }

    func testClearKeepingPins() throws {
        let store = makeStore()
        store.add(try captureText("a"))
        store.add(try captureText("b"))
        store.togglePin(store.items[0])
        store.clear(keepPinned: true)
        XCTAssertEqual(store.items.map(\.title), ["b"])
        store.clear(keepPinned: false)
        XCTAssertTrue(store.items.isEmpty)
    }

    func testTotalBytes() throws {
        let store = makeStore()
        store.add(try captureText("abc"))
        XCTAssertGreaterThan(store.totalBytes, 0)
    }

    func testGroupKeepsChildTitlesAndThumbnailsAcrossRelaunch() throws {
        let store = makeStore()
        pasteboard.clearContents()
        let items: [NSPasteboardItem] = [(30, 20), (40, 10), (8, 8)].map { w, h in
            let item = NSPasteboardItem()
            item.setData(pngData(width: w, height: h), forType: .png)
            return item
        }
        pasteboard.writeObjects(items)
        store.add(try XCTUnwrap(ClipCapture.capture(pasteboard, ignoreConfidential: true)))

        let reloaded = makeStore()
        let item = try XCTUnwrap(reloaded.items.first)
        XCTAssertTrue(item.isGroup)
        XCTAssertEqual(item.childCount, 3)
        XCTAssertNotNil(reloaded.thumbnail(for: item, child: 2))
        XCTAssertNil(reloaded.thumbnail(for: item, child: 5))
    }

    func testOldHistoryWithoutGroupsStillLoads() throws {
        let json = """
        [{"id":"\(UUID().uuidString)","date":"2026-01-01T00:00:00Z","kind":"text","title":"old",
          "pinned":false,"hash":"x","entries":[["public.utf8-plain-text"]],"byteCount":3,"hasThumbnail":false}]
        """
        try Data(json.utf8).write(to: tempDir.appendingPathComponent("index.json"))
        let store = makeStore()
        XCTAssertEqual(store.items.first?.title, "old")
        XCTAssertFalse(store.items.first?.isGroup ?? true)
    }
}

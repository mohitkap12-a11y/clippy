import AppKit
import SwiftUI
import Carbon.HIToolbox
import XCTest
@testable import Clippy

final class FilterAndSearchTests: XCTestCase {
    func testFilters() {
        XCTAssertTrue(ClipFilter.all.matches(.other))
        XCTAssertTrue(ClipFilter.text.matches(.richText))
        XCTAssertTrue(ClipFilter.text.matches(.color))
        XCTAssertFalse(ClipFilter.text.matches(.image))
        XCTAssertTrue(ClipFilter.images.matches(.image))
        XCTAssertTrue(ClipFilter.files.matches(.file))
        XCTAssertTrue(ClipFilter.links.matches(.link))
        XCTAssertFalse(ClipFilter.links.matches(.text))
    }

    func testSearchLooksAtTitleTextAppAndDetail() {
        let item = ClipItem(
            id: UUID(), date: Date(), kind: .file, title: "Q4-plan.pdf", detail: "~/Documents",
            plainText: "/Users/me/Documents/Q4-plan.pdf", sourceBundleID: nil, sourceName: "Finder",
            pinned: false, hash: "h", entries: [], byteCount: 0, hasThumbnail: false
        )
        XCTAssertTrue(item.matches(query: ""))
        XCTAssertTrue(item.matches(query: "q4"))
        XCTAssertTrue(item.matches(query: "/users/me"))
        XCTAssertTrue(item.matches(query: "finder"))
        XCTAssertTrue(item.matches(query: "documents"))
        XCTAssertFalse(item.matches(query: "invoice"))
    }

    func testMenuTitleIsShortAndOneLine() {
        let item = ClipItem(
            id: UUID(), date: Date(), kind: .text, title: String(repeating: "word\n", count: 30), detail: nil,
            plainText: nil, sourceBundleID: nil, sourceName: nil, pinned: false, hash: "h",
            entries: [], byteCount: 0, hasThumbnail: false
        )
        XCTAssertLessThanOrEqual(item.menuTitle.count, 48)
        XCTAssertFalse(item.menuTitle.contains("\n"))
    }

    func testHexColourParsing() {
        XCTAssertNotNil(Color(hex: "#F25C54"))
        XCTAssertNotNil(Color(hex: "abc"))
        XCTAssertNil(Color(hex: "#12345"))
        XCTAssertNil(Color(hex: "zzzzzz"))
    }
}

final class KeyNamesTests: XCTestCase {
    func testDisplayUsesAppleOrder() {
        XCTAssertEqual(KeyNames.display(modifiers: cmdKey | shiftKey, key: "V"), "⇧⌘V")
        XCTAssertEqual(KeyNames.display(modifiers: cmdKey | shiftKey | optionKey | controlKey, key: "K"), "⌃⌥⇧⌘K")
    }

    func testCarbonModifiers() {
        XCTAssertEqual(KeyNames.carbonModifiers([.command, .shift]), cmdKey | shiftKey)
        XCTAssertEqual(KeyNames.carbonModifiers([.option]), optionKey)
        XCTAssertEqual(KeyNames.carbonModifiers([]), 0)
    }

    func testDefaultShortcutIsShiftCommandV() {
        XCTAssertEqual(Prefs.defaultKeyCode, kVK_ANSI_V)
        XCTAssertEqual(KeyNames.display(modifiers: Prefs.defaultModifiers, key: "V"), "⇧⌘V")
    }
}

final class PanelModelTests: ClippyTestCase {
    private func filledModel() throws -> (PanelModel, HistoryStore) {
        let store = makeStore()
        for t in ["alpha", "https://example.com/x", "beta", "gamma"] { store.add(try captureText(t)) }
        store.togglePin(store.items.first { $0.title == "beta" }!)
        let model = PanelModel(store: store)
        model.reset()
        return (model, store)
    }

    func testPinnedComeFirstButLatestRecentIsSelected() throws {
        let (model, _) = try filledModel()
        XCTAssertEqual(model.ordered.map(\.title), ["beta", "gamma", "https://example.com/x", "alpha"])
        XCTAssertEqual(model.selectedItem?.title, "gamma")
    }

    func testMoveClampsAtTheEnds() throws {
        let (model, _) = try filledModel()
        model.move(by: -10)
        XCTAssertEqual(model.selectedItem?.title, "beta")
        model.move(by: 10)
        XCTAssertEqual(model.selectedItem?.title, "alpha")
    }

    func testQueryAndFilterNarrowTheList() throws {
        let (model, _) = try filledModel()
        model.query = "ALP"
        XCTAssertEqual(model.ordered.map(\.title), ["alpha"])
        model.query = ""
        model.filter = .links
        XCTAssertEqual(model.ordered.map(\.title), ["https://example.com/x"])
    }

    func testCycleFilterWraps() throws {
        let (model, _) = try filledModel()
        model.cycleFilter(by: -1)
        XCTAssertEqual(model.filter, .links)
        model.cycleFilter(by: 1)
        XCTAssertEqual(model.filter, .all)
    }

    func testDeleteSelectedMovesHighlightToNeighbour() throws {
        let (model, store) = try filledModel()
        model.deleteSelected()
        XCTAssertFalse(store.items.contains { $0.title == "gamma" })
        XCTAssertEqual(model.selectedItem?.title, "https://example.com/x")
    }

    func testTogglePinSelected() throws {
        let (model, store) = try filledModel()
        model.togglePinSelected()
        XCTAssertTrue(store.items.first { $0.title == "gamma" }!.pinned)
    }
}

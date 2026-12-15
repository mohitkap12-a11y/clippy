import XCTest
@testable import Clippy

final class CollectionTests: ClippyTestCase {
    func testAddRemoveAndRelaunch() throws {
        let store = makeStore()
        store.add(try captureText("hello"))
        let work = store.createCollection(named: "  Email replies \n")
        XCTAssertEqual(work.name, "Email replies")

        store.toggleItem(store.items[0], in: work.id)
        XCTAssertEqual(store.items(in: work.id).map(\.title), ["hello"])

        let reloaded = makeStore()
        XCTAssertEqual(reloaded.collections.map(\.name), ["Email replies"])
        XCTAssertEqual(reloaded.items(in: work.id).map(\.title), ["hello"])

        store.toggleItem(store.items[0], in: work.id)
        XCTAssertTrue(store.items(in: work.id).isEmpty)
        XCTAssertNil(store.items[0].collections)
    }

    func testAnItemCanBeInSeveralCollections() throws {
        let store = makeStore()
        store.add(try captureText("shared"))
        let a = store.createCollection(named: "A")
        let b = store.createCollection(named: "B")
        store.setItem(store.items[0], in: a.id, true)
        store.setItem(store.items[0], in: b.id, true)
        store.setItem(store.items[0], in: b.id, true)
        XCTAssertEqual(store.items[0].collections, [a.id, b.id])
    }

    func testCollectedItemsSurviveLimitsAndClear() throws {
        let store = makeStore(maxItems: 2)
        store.add(try captureText("saved"))
        let c = store.createCollection(named: "Keep")
        store.setItem(store.items[0], in: c.id, true)
        for i in 1...5 { store.add(try captureText("item \(i)")) }
        XCTAssertTrue(store.items.contains { $0.title == "saved" })
        XCTAssertEqual(store.items.filter { !$0.isKept }.count, 2)

        store.clear(keepPinned: true)
        XCTAssertEqual(store.items.map(\.title), ["saved"])
    }

    func testCopyingAgainKeepsMembership() throws {
        let store = makeStore()
        store.add(try captureText("again"))
        let c = store.createCollection(named: "C")
        store.setItem(store.items[0], in: c.id, true)
        store.add(try captureText("other"))
        store.add(try captureText("again"))
        XCTAssertEqual(store.items[0].title, "again")
        XCTAssertTrue(store.items[0].isIn(c.id))
    }

    func testDeletingACollectionKeepsItsItems() throws {
        let store = makeStore()
        store.add(try captureText("note"))
        let c = store.createCollection(named: "Gone")
        store.setItem(store.items[0], in: c.id, true)
        store.deleteCollection(c.id)
        XCTAssertTrue(store.collections.isEmpty)
        XCTAssertEqual(store.items.map(\.title), ["note"])
        XCTAssertFalse(store.items[0].isCollected)
    }

    func testRenameAndReorder() {
        let store = makeStore()
        let a = store.createCollection(named: "A")
        let b = store.createCollection(named: "B")
        store.renameCollection(a.id, to: "Addresses")
        store.renameCollection(b.id, to: "   ")
        store.moveCollection(b.id, by: -1)
        XCTAssertEqual(store.collections.map(\.name), ["Untitled", "Addresses"])
    }

    func testModelTabsIncludeCollections() throws {
        let store = makeStore()
        store.add(try captureText("in it"))
        store.add(try captureText("not in it"))
        let c = store.createCollection(named: "Code")
        store.setItem(store.items.first { $0.title == "in it" }!, in: c.id, true)

        let model = PanelModel(store: store)
        model.reset()
        model.cycleFilter(by: -1)
        XCTAssertEqual(model.collection, c.id)
        XCTAssertEqual(model.ordered.map(\.title), ["in it"])
        model.cycleFilter(by: 1)
        XCTAssertEqual(model.tab, .filter(.all))
        XCTAssertNil(model.collection)
    }

    func testDeleteInsideACollectionOnlyRemovesFromIt() throws {
        let store = makeStore()
        store.add(try captureText("keep me"))
        let c = store.createCollection(named: "C")
        store.setItem(store.items[0], in: c.id, true)

        let model = PanelModel(store: store)
        model.tab = .collection(c.id)
        model.selection = RowID(item: store.items[0].id, child: nil)
        model.deleteSelected()
        XCTAssertEqual(store.items.map(\.title), ["keep me"])
        XCTAssertTrue(store.items(in: c.id).isEmpty)
    }

    func testNamingANewCollectionAddsTheItemAndOpensIt() throws {
        let store = makeStore()
        store.add(try captureText("snippet"))
        let model = PanelModel(store: store)
        model.startNewCollection(adding: store.items[0])
        model.namingText = "Snippets"
        model.commitNaming()
        XCTAssertNil(model.naming)
        let created = try XCTUnwrap(store.collections.first)
        XCTAssertEqual(created.name, "Snippets")
        XCTAssertEqual(model.collection, created.id)
        XCTAssertEqual(store.items(in: created.id).map(\.title), ["snippet"])
    }

    func testEmptyNameCreatesNothing() {
        let store = makeStore()
        let model = PanelModel(store: store)
        model.startNewCollection()
        model.namingText = "  "
        model.commitNaming()
        XCTAssertTrue(store.collections.isEmpty)
    }
}

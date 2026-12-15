import SwiftUI
import Combine

/// A row in the popup: a history item, or one item inside an expanded group
/// (several files or images copied together).
struct RowID: Hashable {
    let item: UUID
    let child: Int?
}

struct PanelRow: Identifiable, Hashable {
    let item: ClipItem
    let child: Int?
    /// ⌘1–⌘9 position among top-level items; nil for child rows.
    let number: Int?

    var id: RowID { RowID(item: item.id, child: child) }
    var isChild: Bool { child != nil }
}

final class PanelModel: ObservableObject {
    @Published var query = ""
    @Published var filter: ClipFilter = .all
    /// The open collection tab; nil shows history with `filter`.
    @Published var collection: UUID?
    /// Typing a collection name in the tab bar (new or rename).
    @Published var naming: Naming?
    @Published var namingText = ""

    enum Naming: Equatable {
        /// A new collection; the item is added to it once named.
        case new(adding: UUID?)
        case rename(UUID)
    }
    @Published var selection: RowID?
    @Published var expanded: Set<UUID> = []
    @Published var focusToken = 0

    private let store: HistoryStore
    private var cancellables = Set<AnyCancellable>()

    init(store: HistoryStore = .shared) {
        self.store = store
        // Keep a valid highlight when the list changes under the user.
        Publishers.CombineLatest4($query, $filter, $collection, store.$items)
            .receive(on: RunLoop.main)
            .sink { [weak self] _, _, _, _ in self?.ensureSelection() }
            .store(in: &cancellables)
        // A deleted collection's tab closes.
        store.$collections
            .receive(on: RunLoop.main)
            .sink { [weak self] list in
                guard let self, let id = self.collection, !list.contains(where: { $0.id == id }) else { return }
                self.collection = nil
            }
            .store(in: &cancellables)
    }

    var collections: [ClipCollection] { store.collections }
    var openCollection: ClipCollection? { store.collection(collection) }

    private var filtered: [ClipItem] {
        if let collection {
            return store.items.filter { $0.isIn(collection) && $0.matches(query: query) }
        }
        return store.items.filter { filter.matches($0) && $0.matches(query: query) }
    }

    /// Inside a collection everything is one list, newest first.
    var pinned: [ClipItem] { collection == nil ? filtered.filter(\.pinned) : [] }
    var recent: [ClipItem] { collection == nil ? filtered.filter { !$0.pinned } : filtered }
    /// Top-level items in on-screen order: pinned first, then recent.
    var ordered: [ClipItem] { pinned + recent }

    var pinnedRows: [PanelRow] { rows(for: pinned, startingAt: 0) }
    var recentRows: [PanelRow] { rows(for: recent, startingAt: pinned.count) }
    /// Every visible row, with expanded groups' items under them.
    var rows: [PanelRow] { pinnedRows + recentRows }

    private func rows(for items: [ClipItem], startingAt offset: Int) -> [PanelRow] {
        var out: [PanelRow] = []
        for (i, item) in items.enumerated() {
            out.append(PanelRow(item: item, child: nil, number: offset + i))
            if item.isGroup, expanded.contains(item.id) {
                for c in 0..<item.childCount {
                    out.append(PanelRow(item: item, child: c, number: nil))
                }
            }
        }
        return out
    }

    var selectedRow: PanelRow? {
        let all = rows
        return all.first { $0.id == selection } ?? all.first
    }

    /// The highlighted history item (the group, for a child row).
    var selectedItem: ClipItem? { selectedRow?.item }

    func reset() {
        query = ""
        filter = .all
        collection = nil
        naming = nil
        expanded = []
        let first = recent.first ?? pinned.first
        selection = first.map { RowID(item: $0.id, child: nil) }
        focusToken += 1
    }

    private func ensureSelection() {
        let all = rows
        if let selection, all.contains(where: { $0.id == selection }) { return }
        selection = all.first?.id
    }

    func select(_ row: PanelRow) {
        selection = row.id
    }

    func move(by delta: Int) {
        let all = rows
        guard !all.isEmpty else { return }
        let current = all.firstIndex { $0.id == selection } ?? -1
        let next = min(max(current + delta, 0), all.count - 1)
        selection = all[next].id
    }

    /// The tabs in order: All, Text, Images, Files, Links, then collections.
    enum Tab: Hashable {
        case filter(ClipFilter)
        case collection(UUID)
    }

    var tabs: [Tab] { ClipFilter.allCases.map(Tab.filter) + store.collections.map { Tab.collection($0.id) } }

    var tab: Tab {
        get { collection.map(Tab.collection) ?? .filter(filter) }
        set {
            switch newValue {
            case .filter(let f): collection = nil; filter = f
            case .collection(let id): filter = .all; collection = id
            }
        }
    }

    /// ⇥ and ⇧⇥ step through the filters and then the collections.
    func cycleFilter(by delta: Int) {
        let all = tabs
        let idx = all.firstIndex(of: tab) ?? 0
        tab = all[(idx + delta + all.count) % all.count]
    }

    // MARK: Collections

    func startNewCollection(adding item: ClipItem? = nil) {
        namingText = ""
        naming = .new(adding: item?.id)
    }

    func startRename(_ collection: ClipCollection) {
        namingText = collection.name
        naming = .rename(collection.id)
    }

    func cancelNaming() { naming = nil }

    /// Enter in the name field: creates (and opens) or renames the collection.
    func commitNaming() {
        guard let naming else { return }
        self.naming = nil
        let name = namingText.trimmingCharacters(in: .whitespacesAndNewlines)
        switch naming {
        case .new(let adding):
            guard !name.isEmpty else { return }
            let created = store.createCollection(named: name)
            if let adding, let item = store.items.first(where: { $0.id == adding }) {
                store.setItem(item, in: created.id, true)
                selection = RowID(item: item.id, child: nil)
            }
            collection = created.id
        case .rename(let id):
            if !name.isEmpty { store.renameCollection(id, to: name) }
        }
    }

    func toggleSelected(in collection: UUID) {
        guard let item = selectedItem else { return }
        store.toggleItem(item, in: collection)
    }

    // MARK: Groups

    func isExpanded(_ item: ClipItem) -> Bool { expanded.contains(item.id) }

    func toggleExpanded(_ item: ClipItem) {
        guard item.isGroup else { return }
        if expanded.contains(item.id) {
            collapse(item)
        } else {
            expanded.insert(item.id)
        }
    }

    /// → on a group opens it and highlights its first item. Returns false
    /// when there is nothing to expand, so the key can go to the search field.
    @discardableResult
    func expandSelected() -> Bool {
        guard let row = selectedRow, row.child == nil, row.item.isGroup else { return false }
        expanded.insert(row.item.id)
        selection = RowID(item: row.item.id, child: 0)
        return true
    }

    /// ← on a group or one of its items closes it and highlights the group.
    @discardableResult
    func collapseSelected() -> Bool {
        guard let row = selectedRow, row.item.isGroup, expanded.contains(row.item.id) else { return false }
        collapse(row.item)
        return true
    }

    private func collapse(_ item: ClipItem) {
        expanded.remove(item.id)
        if selection?.item == item.id { selection = RowID(item: item.id, child: nil) }
    }

    // MARK: Actions

    func pasteSelected(plainText: Bool) {
        guard let row = selectedRow else { return }
        Paster.paste(row.item, child: row.child, plainText: plainText)
    }

    func paste(at index: Int) {
        let list = ordered
        guard list.indices.contains(index) else { return }
        Paster.paste(list[index], plainText: false)
    }

    func openSelected() {
        guard let row = selectedRow, row.item.isOpenable else { return }
        Paster.open(row.item, child: row.child)
    }

    func togglePinSelected() {
        guard let item = selectedItem else { return }
        store.togglePin(item)
    }

    /// ⌘⌫ clears the item from Clippy; inside a collection it only takes
    /// the item out of that collection.
    func deleteSelected() {
        guard let item = selectedItem else { return }
        if let collection {
            removeHighlight(from: item)
            store.setItem(item, in: collection, false)
            return
        }
        removeHighlight(from: item)
        store.delete(item)
    }

    /// Moves the highlight to the next item (or the one before) when `item`
    /// leaves the list.
    private func removeHighlight(from item: ClipItem) {
        let list = ordered
        if let idx = list.firstIndex(where: { $0.id == item.id }) {
            let neighbour = list.indices.contains(idx + 1) ? list[idx + 1] : (idx > 0 ? list[idx - 1] : nil)
            selection = neighbour.map { RowID(item: $0.id, child: nil) }
        }
        expanded.remove(item.id)
    }
}

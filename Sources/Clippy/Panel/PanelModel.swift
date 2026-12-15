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
    @Published var selection: RowID?
    @Published var expanded: Set<UUID> = []
    @Published var focusToken = 0

    private let store: HistoryStore
    private var cancellables = Set<AnyCancellable>()

    init(store: HistoryStore = .shared) {
        self.store = store
        // Keep a valid highlight when the list changes under the user.
        Publishers.CombineLatest3($query, $filter, store.$items)
            .receive(on: RunLoop.main)
            .sink { [weak self] _, _, _ in self?.ensureSelection() }
            .store(in: &cancellables)
    }

    private var filtered: [ClipItem] {
        store.items.filter { filter.matches($0.kind) && $0.matches(query: query) }
    }

    var pinned: [ClipItem] { filtered.filter(\.pinned) }
    var recent: [ClipItem] { filtered.filter { !$0.pinned } }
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

    func cycleFilter(by delta: Int) {
        let all = ClipFilter.allCases
        let idx = all.firstIndex(of: filter) ?? 0
        filter = all[(idx + delta + all.count) % all.count]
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

    func deleteSelected() {
        guard let item = selectedItem else { return }
        let list = ordered
        if let idx = list.firstIndex(of: item) {
            let neighbour = list.indices.contains(idx + 1) ? list[idx + 1] : (idx > 0 ? list[idx - 1] : nil)
            selection = neighbour.map { RowID(item: $0.id, child: nil) }
        }
        expanded.remove(item.id)
        store.delete(item)
    }
}

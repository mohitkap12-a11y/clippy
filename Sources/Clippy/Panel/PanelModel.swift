import SwiftUI
import Combine

final class PanelModel: ObservableObject {
    @Published var query = ""
    @Published var filter: ClipFilter = .all
    @Published var selection: UUID?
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
    /// The on-screen order: pinned first, then recent.
    var ordered: [ClipItem] { pinned + recent }

    var selectedItem: ClipItem? {
        let list = ordered
        return list.first { $0.id == selection } ?? list.first
    }

    func reset() {
        query = ""
        filter = .all
        selection = recent.first?.id ?? pinned.first?.id
        focusToken += 1
    }

    private func ensureSelection() {
        let list = ordered
        if let selection, list.contains(where: { $0.id == selection }) { return }
        selection = list.first?.id
    }

    func move(by delta: Int) {
        let list = ordered
        guard !list.isEmpty else { return }
        let current = list.firstIndex { $0.id == selection } ?? -1
        let next = min(max(current + delta, 0), list.count - 1)
        selection = list[next].id
    }

    func cycleFilter(by delta: Int) {
        let all = ClipFilter.allCases
        let idx = all.firstIndex(of: filter) ?? 0
        filter = all[(idx + delta + all.count) % all.count]
    }

    func pasteSelected(plainText: Bool) {
        guard let item = selectedItem else { return }
        Paster.paste(item, plainText: plainText)
    }

    func paste(at index: Int) {
        let list = ordered
        guard list.indices.contains(index) else { return }
        Paster.paste(list[index], plainText: false)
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
            selection = neighbour?.id
        }
        store.delete(item)
    }
}

import SwiftUI
import AppKit

/// Colours for the popup. Light mode gets a near-solid background, darker
/// secondary text and a stronger highlight, so it reads well over any window.
struct PanelPalette {
    let isLight: Bool

    init(_ scheme: ColorScheme) { isLight = scheme == .light }

    var backdrop: Color { isLight ? Color(nsColor: .windowBackgroundColor).opacity(0.94) : Color.black.opacity(0.12) }
    var border: Color { isLight ? Color.black.opacity(0.18) : Color.white.opacity(0.14) }
    var divider: Color { isLight ? Color.black.opacity(0.10) : Color.white.opacity(0.08) }
    var secondaryText: Color { isLight ? Color.black.opacity(0.64) : Color.white.opacity(0.62) }
    var tertiaryText: Color { isLight ? Color.black.opacity(0.46) : Color.white.opacity(0.42) }
    var hoverFill: Color { isLight ? Color.black.opacity(0.05) : Color.white.opacity(0.07) }
    var selectionFill: Color { Color.accentColor.opacity(isLight ? 0.15 : 0.28) }
    var selectionStroke: Color { Color.accentColor.opacity(isLight ? 0.9 : 0.6) }
    var chipFill: Color { isLight ? Color.black.opacity(0.07) : Color.white.opacity(0.08) }
    var keyFill: Color { isLight ? Color.black.opacity(0.08) : Color.white.opacity(0.10) }
}

struct HistoryView: View {
    @ObservedObject var model: PanelModel
    @ObservedObject private var store = HistoryStore.shared
    /// Rows update as images are read (Copy Text, or why there is none).
    @ObservedObject private var recognizer = TextRecognizer.shared
    @FocusState private var searchFocused: Bool
    @FocusState private var nameFocused: Bool
    @Environment(\.colorScheme) private var scheme

    private var palette: PanelPalette { PanelPalette(scheme) }

    var body: some View {
        let pinnedRows = model.pinnedRows
        let recentRows = model.recentRows

        VStack(spacing: 0) {
            header
            filterBar
            Rectangle().fill(palette.divider).frame(height: 1)
            if pinnedRows.isEmpty && recentRows.isEmpty {
                EmptyStateView(
                    filtered: !model.query.isEmpty || model.filter != .all,
                    collection: model.query.isEmpty ? model.openCollection?.name : nil,
                    palette: palette
                )
            } else {
                list(pinned: pinnedRows, recent: recentRows)
            }
            Rectangle().fill(palette.divider).frame(height: 1)
            footer
        }
        .frame(width: PanelMetrics.width, height: PanelMetrics.height)
        .background(palette.backdrop)
        .background(VisualEffectView(material: palette.isLight ? .menu : .popover).ignoresSafeArea())
        .clipShape(RoundedRectangle(cornerRadius: px(16), style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: px(16), style: .continuous)
                .strokeBorder(palette.border, lineWidth: 0.5)
        )
        .onAppear { searchFocused = true }
        .onChange(of: model.focusToken) { searchFocused = true }
        .onChange(of: model.naming) { _, naming in
            if naming != nil { DispatchQueue.main.async { nameFocused = true } }
        }
    }

    // MARK: Header

    private var header: some View {
        HStack(spacing: px(8)) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: px(13), weight: .medium))
                .foregroundStyle(palette.secondaryText)
            TextField("Search, or try app:Safari or today", text: $model.query)
                .textFieldStyle(.plain)
                .font(.system(size: px(14)))
                .focused($searchFocused)
            if !model.query.isEmpty {
                Button { model.query = "" } label: {
                    Image(systemName: "xmark.circle.fill").foregroundStyle(palette.tertiaryText)
                }
                .buttonStyle(.plain)
                .help("Clear search")
            }
            searchFilterMenu
            Button {
                SettingsWindowController.shared.show(tab: .support)
            } label: {
                Image(systemName: "heart")
                    .font(.system(size: px(13), weight: .medium))
                    .foregroundStyle(palette.secondaryText)
                    .frame(width: px(26), height: px(26))
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help("Support Clippy")
            Button {
                SettingsWindowController.shared.show()
            } label: {
                Image(systemName: "gearshape")
                    .font(.system(size: px(13), weight: .medium))
                    .foregroundStyle(palette.secondaryText)
                    .frame(width: px(26), height: px(26))
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help("Settings (⌘,)")
        }
        .padding(.horizontal, px(14))
        .padding(.top, px(12))
        .padding(.bottom, px(8))
    }

    /// Narrow the search to one app or a time: fills in app: or a date word.
    private var searchFilterMenu: some View {
        let search = model.search
        let active = search.app != nil || search.period != nil
        return Menu {
            let apps = Array(model.sourceApps.prefix(10))
            if !apps.isEmpty {
                Section("Copied in") {
                    ForEach(apps) { app in
                        Toggle(isOn: Binding(
                            get: { search.app?.caseInsensitiveCompare(app.name) == .orderedSame },
                            set: { on in model.setAppFilter(on ? app.name : nil) }
                        )) {
                            Text("\(app.name)  (\(app.count))")
                        }
                    }
                }
            }
            Section("Copied") {
                ForEach(SearchQuery.Period.allCases, id: \.rawValue) { period in
                    Toggle(period.title, isOn: Binding(
                        get: { search.period == period },
                        set: { on in model.setPeriodFilter(on ? period : nil) }
                    ))
                }
            }
            if active {
                Divider()
                Button("Any App, Any Time") {
                    model.setAppFilter(nil)
                    model.setPeriodFilter(nil)
                }
            }
        } label: {
            Image(systemName: active ? "line.3.horizontal.decrease.circle.fill" : "line.3.horizontal.decrease.circle")
                .font(.system(size: px(13), weight: .medium))
                .foregroundStyle(active ? Color.accentColor : palette.secondaryText)
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
        .frame(width: px(26), height: px(26))
        .help("Filter by app or date")
    }

    /// All, Text, Images, Files, Links, then one tab per collection and +.
    /// The row scrolls sideways when the collections don't fit.
    private var filterBar: some View {
        HStack(spacing: px(6)) {
            ScrollViewReader { proxy in
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: px(4)) {
                        ForEach(ClipFilter.allCases) { f in
                            chip(f.title, symbol: nil, count: nil, on: model.tab == .filter(f)) {
                                model.tab = .filter(f)
                            }
                            .id(PanelModel.Tab.filter(f))
                        }
                        if !store.collections.isEmpty {
                            Rectangle().fill(palette.divider).frame(width: 1, height: px(16)).padding(.horizontal, px(3))
                        }
                        ForEach(store.collections) { c in
                            if model.naming == .rename(c.id) {
                                nameField
                            } else {
                                chip(c.name, symbol: "square.stack", count: store.items(in: c.id).count,
                                     on: model.tab == .collection(c.id)) {
                                    model.tab = .collection(c.id)
                                }
                                .contextMenu { collectionMenu(c) }
                                .id(PanelModel.Tab.collection(c.id))
                            }
                        }
                        if case .new = model.naming {
                            nameField.id("new-collection")
                        } else {
                            Button { model.startNewCollection() } label: {
                                Image(systemName: "plus")
                                    .font(.system(size: px(10.5), weight: .semibold))
                                    .frame(width: px(24), height: px(22))
                                    .background(Capsule().fill(palette.chipFill))
                                    .foregroundStyle(palette.secondaryText)
                                    .contentShape(Capsule())
                            }
                            .buttonStyle(.plain)
                            .help("New Collection")
                        }
                    }
                    .padding(.trailing, px(2))
                }
                .onChange(of: model.tab) { _, tab in
                    withAnimation(.easeOut(duration: 0.15)) { proxy.scrollTo(tab) }
                }
                .onChange(of: model.naming) { _, naming in
                    if case .new = naming {
                        withAnimation(.easeOut(duration: 0.15)) { proxy.scrollTo("new-collection") }
                    }
                }
            }
            Text("\(model.openCollection == nil ? store.items.count : model.ordered.count)")
                .font(.system(size: px(11), weight: .medium, design: .rounded))
                .foregroundStyle(palette.tertiaryText)
                .help(model.openCollection == nil ? "Items in history" : "Items in this collection")
        }
        .padding(.horizontal, px(14))
        .padding(.bottom, px(10))
    }

    private func chip(_ title: String, symbol: String?, count: Int?, on: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: px(4)) {
                if let symbol {
                    Image(systemName: symbol).font(.system(size: px(9.5), weight: .semibold))
                }
                Text(title)
                    .font(.system(size: px(11.5), weight: on ? .semibold : .medium))
                    .lineLimit(1)
                if let count {
                    Text("\(count)")
                        .font(.system(size: px(10), weight: .semibold, design: .rounded))
                        .opacity(0.7)
                }
            }
            .padding(.horizontal, px(10))
            .padding(.vertical, px(4))
            .background(Capsule().fill(on ? Color.accentColor : palette.chipFill))
            .foregroundStyle(on ? Color.white : Color.primary.opacity(0.85))
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
    }

    /// Name a new collection, or rename one, right in the tab bar.
    private var nameField: some View {
        HStack(spacing: px(4)) {
            Image(systemName: "square.stack").font(.system(size: px(9.5), weight: .semibold))
            TextField("Collection name", text: $model.namingText)
                .textFieldStyle(.plain)
                .font(.system(size: px(11.5), weight: .medium))
                .frame(width: px(110))
                .focused($nameFocused)
                .onSubmit { model.commitNaming(); model.focusToken += 1 }
        }
        .padding(.horizontal, px(10))
        .padding(.vertical, px(4))
        .background(Capsule().fill(palette.chipFill))
        .overlay(Capsule().strokeBorder(Color.accentColor, lineWidth: 1.5))
    }

    @ViewBuilder private func collectionMenu(_ c: ClipCollection) -> some View {
        Button("Rename…") { model.startRename(c) }
        let index = store.collections.firstIndex(of: c) ?? 0
        if index > 0 {
            Button("Move Left") { store.moveCollection(c.id, by: -1) }
        }
        if index < store.collections.count - 1 {
            Button("Move Right") { store.moveCollection(c.id, by: 1) }
        }
        Divider()
        Button("Delete Collection", role: .destructive) { store.deleteCollection(c.id) }
    }

    // MARK: List

    private func list(pinned: [PanelRow], recent: [PanelRow]) -> some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: px(2)) {
                    if !pinned.isEmpty {
                        SectionLabel(title: "Pinned", symbol: "pin.fill", color: palette.secondaryText)
                        ForEach(pinned) { row in rowView(row) }
                        if !recent.isEmpty {
                            SectionLabel(title: "Recent", symbol: "clock", color: palette.secondaryText)
                        }
                    }
                    ForEach(recent) { row in rowView(row) }
                }
                .padding(px(8))
            }
            .scrollIndicators(.automatic)
            .onChange(of: model.selection) { _, new in
                guard let new else { return }
                withAnimation(.easeOut(duration: 0.12)) { proxy.scrollTo(new) }
            }
        }
    }

    private func rowView(_ row: PanelRow) -> some View {
        let item = row.item
        let child = row.child
        let open = model.openCollection
        return ClipRow(
            row: row,
            selected: model.selection == row.id,
            expanded: model.isExpanded(item),
            palette: palette,
            collections: store.collections,
            openCollection: open,
            textState: recognizer.state(for: item),
            actions: ClipRowActions(
                select: { model.select(row) },
                paste: { Paster.paste(item, child: child, plainText: false) },
                pastePlain: { Paster.paste(item, child: child, plainText: true) },
                copy: { Paster.copy(item, child: child, plainText: false); PanelController.shared.hide() },
                open: { Paster.open(item, child: child) },
                preview: { model.select(row); PanelController.shared.togglePreview() },
                toggleExpanded: { model.toggleExpanded(item) },
                pin: { store.togglePin(item) },
                delete: { store.delete(item) },
                pasteText: { Paster.paste(text: $0) },
                toggleCollection: { store.toggleItem(item, in: $0) },
                newCollection: { model.startNewCollection(adding: item) },
                removeFromCollection: { if let open { store.setItem(item, in: open.id, false) } },
                copyText: { text in Paster.copy(text: text, record: true); PanelController.shared.hide() }
            )
        )
        .id(row.id)
    }

    // MARK: Footer

    private var footer: some View {
        HStack(spacing: px(11)) {
            KeyHint(keys: "↩", label: "Paste", palette: palette)
            KeyHint(keys: "⌘T", label: "Transform", palette: palette)
            KeyHint(keys: "⌘D", label: "Add to", palette: palette)
            KeyHint(keys: "⌘P", label: "Pin", palette: palette)
            Spacer(minLength: 0)
            KeyHint(keys: "esc", label: "Close", palette: palette)
        }
        .padding(.horizontal, px(14))
        .padding(.vertical, px(8))
    }
}

private struct SectionLabel: View {
    let title: String
    let symbol: String
    let color: Color

    var body: some View {
        Label(title, systemImage: symbol)
            .font(.system(size: px(10.5), weight: .semibold))
            .textCase(.uppercase)
            .foregroundStyle(color)
            .padding(.horizontal, px(8))
            .padding(.top, px(8))
            .padding(.bottom, px(2))
    }
}

private struct KeyHint: View {
    let keys: String
    let label: String
    let palette: PanelPalette

    var body: some View {
        HStack(spacing: px(4)) {
            Text(keys)
                .font(.system(size: px(10), weight: .semibold, design: .rounded))
                .padding(.horizontal, px(4))
                .padding(.vertical, px(1))
                .background(RoundedRectangle(cornerRadius: px(4)).fill(palette.keyFill))
            Text(label)
                .font(.system(size: px(10.5)))
        }
        .foregroundStyle(palette.secondaryText)
    }
}

private struct EmptyStateView: View {
    let filtered: Bool
    /// Set when an empty collection is open.
    var collection: String? = nil
    let palette: PanelPalette

    private var symbol: String { collection != nil ? "square.stack" : (filtered ? "magnifyingglass" : "list.clipboard") }

    private var heading: String {
        if let collection { return "\(collection) is empty" }
        return filtered ? "No matches" : "Nothing copied yet"
    }

    private var message: String {
        if collection != nil { return "Highlight any item in All and press ⌘D, or right-click it → Add to Collection." }
        return filtered ? "Try another word or switch to All." : "Copy text, an image or a file and it shows up here."
    }

    var body: some View {
        VStack(spacing: px(10)) {
            Spacer()
            Image(systemName: symbol)
                .font(.system(size: px(30), weight: .light))
                .foregroundStyle(palette.tertiaryText)
            Text(heading)
                .font(.system(size: px(14), weight: .semibold))
            Text(message)
                .font(.system(size: px(12)))
                .foregroundStyle(palette.secondaryText)
                .multilineTextAlignment(.center)
                .frame(maxWidth: px(260))
            Spacer()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

struct VisualEffectView: NSViewRepresentable {
    var material: NSVisualEffectView.Material

    func makeNSView(context: Context) -> NSVisualEffectView {
        let v = NSVisualEffectView()
        v.material = material
        v.blendingMode = .behindWindow
        v.state = .active
        return v
    }

    func updateNSView(_ nsView: NSVisualEffectView, context: Context) {
        nsView.material = material
    }
}

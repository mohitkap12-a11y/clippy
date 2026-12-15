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
    @FocusState private var searchFocused: Bool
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
                EmptyStateView(filtered: !model.query.isEmpty || model.filter != .all, palette: palette)
            } else {
                list(pinned: pinnedRows, recent: recentRows)
            }
            Rectangle().fill(palette.divider).frame(height: 1)
            footer
        }
        .frame(width: PanelMetrics.width, height: PanelMetrics.height)
        .background(palette.backdrop)
        .background(VisualEffectView(material: palette.isLight ? .menu : .popover).ignoresSafeArea())
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(palette.border, lineWidth: 0.5)
        )
        .onAppear { searchFocused = true }
        .onChange(of: model.focusToken) { searchFocused = true }
    }

    // MARK: Header

    private var header: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(palette.secondaryText)
            TextField("Search clipboard", text: $model.query)
                .textFieldStyle(.plain)
                .font(.system(size: 14))
                .focused($searchFocused)
            if !model.query.isEmpty {
                Button { model.query = "" } label: {
                    Image(systemName: "xmark.circle.fill").foregroundStyle(palette.tertiaryText)
                }
                .buttonStyle(.plain)
                .help("Clear search")
            }
            Button {
                SettingsWindowController.shared.show(tab: .support)
            } label: {
                Image(systemName: "heart")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(palette.secondaryText)
                    .frame(width: 26, height: 26)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help("Support Clippy")
            Button {
                SettingsWindowController.shared.show()
            } label: {
                Image(systemName: "gearshape")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(palette.secondaryText)
                    .frame(width: 26, height: 26)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help("Settings (⌘,)")
        }
        .padding(.horizontal, 14)
        .padding(.top, 12)
        .padding(.bottom, 8)
    }

    private var filterBar: some View {
        HStack(spacing: 4) {
            ForEach(ClipFilter.allCases) { f in
                let on = model.filter == f
                Button { model.filter = f } label: {
                    Text(f.title)
                        .font(.system(size: 11.5, weight: on ? .semibold : .medium))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 4)
                        .background(Capsule().fill(on ? Color.accentColor : palette.chipFill))
                        .foregroundStyle(on ? Color.white : Color.primary.opacity(0.85))
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
            }
            Spacer()
            Text("\(store.items.count)")
                .font(.system(size: 11, weight: .medium, design: .rounded))
                .foregroundStyle(palette.tertiaryText)
                .help("Items in history")
        }
        .padding(.horizontal, 14)
        .padding(.bottom, 10)
    }

    // MARK: List

    private func list(pinned: [PanelRow], recent: [PanelRow]) -> some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 2) {
                    if !pinned.isEmpty {
                        SectionLabel(title: "Pinned", symbol: "pin.fill", color: palette.secondaryText)
                        ForEach(pinned) { row in rowView(row) }
                        if !recent.isEmpty {
                            SectionLabel(title: "Recent", symbol: "clock", color: palette.secondaryText)
                        }
                    }
                    ForEach(recent) { row in rowView(row) }
                }
                .padding(8)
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
        return ClipRow(
            row: row,
            selected: model.selection == row.id,
            expanded: model.isExpanded(item),
            palette: palette,
            actions: ClipRowActions(
                select: { model.select(row) },
                paste: { Paster.paste(item, child: child, plainText: false) },
                pastePlain: { Paster.paste(item, child: child, plainText: true) },
                copy: { Paster.copy(item, child: child, plainText: false); PanelController.shared.hide() },
                open: { Paster.open(item, child: child) },
                preview: { model.select(row); PanelController.shared.togglePreview() },
                toggleExpanded: { model.toggleExpanded(item) },
                pin: { store.togglePin(item) },
                delete: { store.delete(item) }
            )
        )
        .id(row.id)
    }

    // MARK: Footer

    private var footer: some View {
        HStack(spacing: 11) {
            KeyHint(keys: "↩", label: "Paste", palette: palette)
            KeyHint(keys: "space", label: "Preview", palette: palette)
            KeyHint(keys: "→", label: "Expand", palette: palette)
            KeyHint(keys: "⌘P", label: "Pin", palette: palette)
            Spacer(minLength: 0)
            KeyHint(keys: "esc", label: "Close", palette: palette)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
    }
}

private struct SectionLabel: View {
    let title: String
    let symbol: String
    let color: Color

    var body: some View {
        Label(title, systemImage: symbol)
            .font(.system(size: 10.5, weight: .semibold))
            .textCase(.uppercase)
            .foregroundStyle(color)
            .padding(.horizontal, 8)
            .padding(.top, 8)
            .padding(.bottom, 2)
    }
}

private struct KeyHint: View {
    let keys: String
    let label: String
    let palette: PanelPalette

    var body: some View {
        HStack(spacing: 4) {
            Text(keys)
                .font(.system(size: 10, weight: .semibold, design: .rounded))
                .padding(.horizontal, 4)
                .padding(.vertical, 1)
                .background(RoundedRectangle(cornerRadius: 4).fill(palette.keyFill))
            Text(label)
                .font(.system(size: 10.5))
        }
        .foregroundStyle(palette.secondaryText)
    }
}

private struct EmptyStateView: View {
    let filtered: Bool
    let palette: PanelPalette

    var body: some View {
        VStack(spacing: 10) {
            Spacer()
            Image(systemName: filtered ? "magnifyingglass" : "list.clipboard")
                .font(.system(size: 30, weight: .light))
                .foregroundStyle(palette.tertiaryText)
            Text(filtered ? "No matches" : "Nothing copied yet")
                .font(.system(size: 14, weight: .semibold))
            Text(filtered
                 ? "Try another word or switch to All."
                 : "Copy text, an image or a file and it shows up here.")
                .font(.system(size: 12))
                .foregroundStyle(palette.secondaryText)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 260)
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

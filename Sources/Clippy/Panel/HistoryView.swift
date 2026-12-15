import SwiftUI
import AppKit

struct HistoryView: View {
    @ObservedObject var model: PanelModel
    @ObservedObject private var store = HistoryStore.shared
    @FocusState private var searchFocused: Bool

    var body: some View {
        let pinned = model.pinned
        let recent = model.recent

        VStack(spacing: 0) {
            header
            filterBar
            Divider().opacity(0.6)
            if pinned.isEmpty && recent.isEmpty {
                EmptyStateView(filtered: !model.query.isEmpty || model.filter != .all, totalCount: store.items.count)
            } else {
                list(pinned: pinned, recent: recent)
            }
            Divider().opacity(0.6)
            footer
        }
        .frame(width: PanelMetrics.width, height: PanelMetrics.height)
        .background(VisualEffectView(material: .popover).ignoresSafeArea())
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.12), lineWidth: 0.5)
        )
        .onAppear { searchFocused = true }
        .onChange(of: model.focusToken) { searchFocused = true }
    }

    // MARK: Header

    private var header: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(.secondary)
            TextField("Search clipboard", text: $model.query)
                .textFieldStyle(.plain)
                .font(.system(size: 14))
                .focused($searchFocused)
            if !model.query.isEmpty {
                Button { model.query = "" } label: {
                    Image(systemName: "xmark.circle.fill").foregroundStyle(.tertiary)
                }
                .buttonStyle(.plain)
                .help("Clear search")
            }
            Button {
                SettingsWindowController.shared.show()
            } label: {
                Image(systemName: "gearshape")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(.secondary)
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
                Button { model.filter = f } label: {
                    Text(f.title)
                        .font(.system(size: 11.5, weight: model.filter == f ? .semibold : .regular))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 4)
                        .background(
                            Capsule().fill(model.filter == f ? Color.accentColor.opacity(0.9) : Color.primary.opacity(0.06))
                        )
                        .foregroundStyle(model.filter == f ? Color.white : Color.primary.opacity(0.8))
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
            }
            Spacer()
            Text("\(store.items.count)")
                .font(.system(size: 11, weight: .medium, design: .rounded))
                .foregroundStyle(.tertiary)
                .help("Items in history")
        }
        .padding(.horizontal, 14)
        .padding(.bottom, 10)
    }

    // MARK: List

    private func list(pinned: [ClipItem], recent: [ClipItem]) -> some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 2) {
                    if !pinned.isEmpty {
                        SectionLabel(title: "Pinned", symbol: "pin.fill")
                        ForEach(Array(pinned.enumerated()), id: \.element.id) { i, item in
                            row(item, index: i)
                        }
                        if !recent.isEmpty {
                            SectionLabel(title: "Recent", symbol: "clock")
                        }
                    }
                    ForEach(Array(recent.enumerated()), id: \.element.id) { i, item in
                        row(item, index: pinned.count + i)
                    }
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

    private func row(_ item: ClipItem, index: Int) -> some View {
        ClipRow(
            item: item,
            index: index,
            selected: model.selection == item.id,
            onSelect: { model.selection = item.id },
            onPaste: { Paster.paste(item, plainText: false) },
            onPastePlain: { Paster.paste(item, plainText: true) },
            onCopy: { Paster.copy(item, plainText: false); PanelController.shared.hide() },
            onPin: { store.togglePin(item) },
            onDelete: { store.delete(item) }
        )
        .id(item.id)
    }

    // MARK: Footer

    private var footer: some View {
        HStack(spacing: 12) {
            KeyHint(keys: "↩", label: "Paste")
            KeyHint(keys: "⇧↩", label: "Plain text")
            KeyHint(keys: "⌘P", label: "Pin")
            KeyHint(keys: "⌘⌫", label: "Delete")
            Spacer(minLength: 0)
            KeyHint(keys: "esc", label: "Close")
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
    }
}

private struct SectionLabel: View {
    let title: String
    let symbol: String

    var body: some View {
        Label(title, systemImage: symbol)
            .font(.system(size: 10.5, weight: .semibold))
            .textCase(.uppercase)
            .foregroundStyle(.secondary)
            .padding(.horizontal, 8)
            .padding(.top, 8)
            .padding(.bottom, 2)
    }
}

private struct KeyHint: View {
    let keys: String
    let label: String

    var body: some View {
        HStack(spacing: 4) {
            Text(keys)
                .font(.system(size: 10, weight: .semibold, design: .rounded))
                .padding(.horizontal, 4)
                .padding(.vertical, 1)
                .background(RoundedRectangle(cornerRadius: 4).fill(Color.primary.opacity(0.08)))
            Text(label)
                .font(.system(size: 10.5))
        }
        .foregroundStyle(.secondary)
    }
}

private struct EmptyStateView: View {
    let filtered: Bool
    let totalCount: Int

    var body: some View {
        VStack(spacing: 10) {
            Spacer()
            Image(systemName: filtered ? "magnifyingglass" : "list.clipboard")
                .font(.system(size: 30, weight: .light))
                .foregroundStyle(.tertiary)
            Text(filtered ? "No matches" : "Nothing copied yet")
                .font(.system(size: 14, weight: .semibold))
            Text(filtered
                 ? "Try another word or switch to All."
                 : "Copy text, an image or a file and it shows up here.")
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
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

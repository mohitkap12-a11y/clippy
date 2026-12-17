import SwiftUI
import AppKit

struct ClipRowActions {
    let select: () -> Void
    let paste: () -> Void
    let pastePlain: () -> Void
    let copy: () -> Void
    let open: () -> Void
    let preview: () -> Void
    let toggleExpanded: () -> Void
    let pin: () -> Void
    let delete: () -> Void
    let pasteText: (String) -> Void
    let toggleCollection: (UUID) -> Void
    let newCollection: () -> Void
    let removeFromCollection: () -> Void
    /// Copies text found in an image.
    let copyText: (String) -> Void
}

/// One row: a history item, a group of items copied together, or (indented)
/// one item inside an expanded group.
struct ClipRow: View {
    let row: PanelRow
    let selected: Bool
    let expanded: Bool
    let palette: PanelPalette
    var collections: [ClipCollection] = []
    /// The collection tab the row is shown in, if any.
    var openCollection: ClipCollection? = nil
    /// Progress reading text in this image, if any.
    var textState: TextRecognizer.ReadState? = nil
    let actions: ClipRowActions

    @State private var hovering = false

    private var item: ClipItem { row.item }
    private var child: Int? { row.child }

    var body: some View {
        HStack(spacing: px(10)) {
            if item.isGroup && child == nil {
                Button(action: actions.toggleExpanded) {
                    Image(systemName: "chevron.right")
                        .font(.system(size: px(10), weight: .bold))
                        .rotationEffect(.degrees(expanded ? 90 : 0))
                        .foregroundStyle(palette.secondaryText)
                        .frame(width: px(14), height: px(40))
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help(expanded ? "Collapse (←)" : "Show each item (→)")
            }

            thumbnail

            VStack(alignment: .leading, spacing: px(3)) {
                Text(title)
                    .font(.system(size: px(child == nil ? 13 : 12.5)))
                    .lineLimit(child == nil && (item.kind == .text || item.kind == .richText) ? 2 : 1)
                    .truncationMode(.middle)
                    .foregroundStyle(.primary)
                HStack(spacing: px(5)) {
                    if child == nil, let icon = AppIconCache.icon(for: item.sourceBundleID) {
                        Image(nsImage: icon).resizable().frame(width: px(12), height: px(12))
                    }
                    Text(metaLine)
                        .font(.system(size: px(11)))
                        .foregroundStyle(palette.secondaryText)
                        .lineLimit(1)
                    if child == nil, item.hasRecognizedText {
                        Image(systemName: "text.viewfinder")
                            .font(.system(size: px(10), weight: .medium))
                            .foregroundStyle(palette.secondaryText)
                            .help("Has text: search it, or right-click → Copy Text")
                    }
                    if child == nil, let expiry = item.expiresAt, !item.isKept {
                        ExpiryLabel(date: expiry, palette: palette)
                    }
                }
            }

            Spacer(minLength: 4)

            if hovering || selected {
                HStack(spacing: px(2)) {
                    if child == nil, !item.isOpenable, let action = smartActions.first {
                        RowIconButton(symbol: action.symbol, help: "\(action.title) (⌘O)", palette: palette) {
                            PanelController.shared.hide()
                            action.perform()
                        }
                    }
                    if item.isOpenable {
                        RowIconButton(symbol: item.kind == .link ? "arrow.up.right.square" : "arrow.up.forward.app",
                                      help: item.kind == .link ? "Open link (⌘O)" : "Open (⌘O)",
                                      palette: palette, action: actions.open)
                    }
                    if item.kind == .image || item.kind == .file {
                        RowIconButton(symbol: "eye", help: "Quick Look (Space)", palette: palette, action: actions.preview)
                    }
                    if child == nil, hovering {
                        RowIconButton(symbol: item.pinned ? "pin.slash" : "pin", help: item.pinned ? "Unpin" : "Pin",
                                      palette: palette, action: actions.pin)
                        if let openCollection {
                            RowIconButton(symbol: "minus.circle", help: "Remove from \(openCollection.name) (⌘⌫)",
                                          palette: palette, action: actions.removeFromCollection)
                        } else {
                            RowIconButton(symbol: "xmark.circle", help: "Clear from Clippy (⌘⌫). The original stays where it is.", palette: palette, action: actions.delete)
                        }
                    }
                }
            } else if item.pinned && child == nil {
                Image(systemName: "pin.fill")
                    .font(.system(size: px(10)))
                    .foregroundStyle(palette.secondaryText)
            }

            if let number = row.number, number < 9 {
                Text("⌘\(number + 1)")
                    .font(.system(size: px(10), weight: .medium, design: .rounded))
                    .foregroundStyle(palette.tertiaryText)
                    .frame(width: px(22), alignment: .trailing)
            }
        }
        .padding(.leading, px(child == nil ? 10 : 34))
        .padding(.trailing, px(10))
        .padding(.vertical, px(child == nil ? 8 : 5))
        .background(
            RoundedRectangle(cornerRadius: px(10), style: .continuous)
                .fill(selected ? palette.selectionFill : (hovering ? palette.hoverFill : Color.clear))
        )
        .overlay(
            RoundedRectangle(cornerRadius: px(10), style: .continuous)
                .strokeBorder(selected ? palette.selectionStroke : Color.clear, lineWidth: palette.isLight ? 1.5 : 1)
        )
        .contentShape(RoundedRectangle(cornerRadius: px(10), style: .continuous))
        .onHover { hovering = $0 }
        .onTapGesture(count: 2, perform: actions.paste)
        .simultaneousGesture(TapGesture().onEnded { actions.select() })
        .contextMenu { menu }
        .animation(.easeOut(duration: 0.1), value: hovering)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityAction(named: "Paste", actions.paste)
    }

    @ViewBuilder private var menu: some View {
        if item.isGroup && child == nil {
            Button("Paste All \(item.childCount)", action: actions.paste)
            Button(expanded ? "Hide Items" : "Show Each Item", action: actions.toggleExpanded)
        } else {
            Button("Paste", action: actions.paste)
        }
        if item.plainText != nil, item.kind != .text {
            Button("Paste as Plain Text", action: actions.pastePlain)
        }
        if child == nil, let text = item.transformableText {
            Menu("Paste As") {
                ForEach(TextTransform.Category.allCases) { category in
                    Section(category.title) {
                        ForEach(category.transforms) { transform in
                            let result = transform.apply(text)
                            Button(transform.title) { if let result { actions.pasteText(result) } }
                                .disabled(result == nil || result == text)
                        }
                    }
                }
                Divider()
                Text(TextTransform.counts(text).summary)
            }
        }
        Button("Copy", action: actions.copy)
        if item.isOpenable {
            Divider()
            Button(item.kind == .link ? "Open Link" : "Open", action: actions.open)
            if item.kind == .file {
                Button("Show in Finder") {
                    NSWorkspace.shared.activateFileViewerSelecting(item.openURLs(child: child))
                    PanelController.shared.hide()
                }
            }
        }
        if item.kind == .image || item.kind == .file || item.kind == .richText || item.kind == .color {
            Button("Quick Look", action: actions.preview)
        }
        if child == nil, item.hasRecognizedText, let text = item.recognizedText {
            Divider()
            Button("Copy Text") { actions.copyText(text) }
            Button("Paste Text") { actions.pasteText(text) }
        } else if child == nil, Prefs.findTextInImages, TextRecognizer.isCandidate(item) {
            Divider()
            textStatus
        }
        if child == nil, !smartActions.isEmpty {
            Divider()
            ForEach(smartActions) { action in
                Button {
                    PanelController.shared.hide()
                    action.perform()
                } label: {
                    Label(action.title, systemImage: action.symbol)
                }
            }
        }
        if child == nil {
            Divider()
            Button(item.pinned ? "Unpin" : "Pin", action: actions.pin)
            Menu("Add to Collection") {
                ForEach(collections) { c in
                    Toggle(c.name, isOn: Binding(get: { item.isIn(c.id) }, set: { _ in actions.toggleCollection(c.id) }))
                }
                if !collections.isEmpty { Divider() }
                Button("New Collection…", action: actions.newCollection)
            }
            if let openCollection {
                Button("Remove from \(openCollection.name)", action: actions.removeFromCollection)
            }
            Button("Clear from Clippy", role: .destructive, action: actions.delete)
        }
    }

    private var smartActions: [SmartAction] { SmartActions.actions(for: item) }

    /// Why an image has no Copy Text yet, and a way to try again.
    @ViewBuilder private var textStatus: some View {
        switch textState {
        case .waiting?, .reading?:
            Text("Reading Text…")
        case .unreadable(let protected)?:
            if protected {
                Text("Text: the file is in a protected folder")
                Button("Read Text Now") { TextRecognizer.shared.readAgain(item) }
                Button("Allow Full Disk Access…") { Permissions.openFullDiskAccessSettings() }
            } else {
                Text("Text: couldn’t open this image")
                Button("Read Text Again") { TextRecognizer.shared.readAgain(item) }
            }
        case nil:
            if item.recognizedText == "" {
                Text("No Text Found")
            } else {
                Text("Text Not Read Yet")
            }
            Button("Read Text Again") { TextRecognizer.shared.readAgain(item) }
        }
    }

    private var title: String {
        if let child, let titles = item.childTitles, titles.indices.contains(child) { return titles[child] }
        return item.title
    }

    private var metaLine: String {
        if let child { return "\(child + 1) of \(item.childCount)" }
        var parts: [String] = []
        if let name = item.sourceName { parts.append(name) }
        parts.append(Self.relative.localizedString(for: item.date, relativeTo: Date()))
        if let detail = item.detail { parts.append(detail) }
        return parts.joined(separator: " · ")
    }

    @ViewBuilder private var thumbnail: some View {
        if item.isGroup && child == nil {
            StackThumbnail(item: item, palette: palette)
        } else {
            ClipThumbnail(item: item, child: child, size: child == nil ? 40 : 32, palette: palette)
        }
    }

    private static let relative: RelativeDateTimeFormatter = {
        let f = RelativeDateTimeFormatter()
        f.unitsStyle = .abbreviated
        return f
    }()
}

/// "Clears in 4 min" on a sensitive copy, counting down.
private struct ExpiryLabel: View {
    let date: Date
    let palette: PanelPalette

    var body: some View {
        TimelineView(.periodic(from: .now, by: 15)) { context in
            let minutes = max(1, Int(ceil(date.timeIntervalSince(context.date) / 60)))
            Label("Clears in \(minutes) min", systemImage: "timer")
                .font(.system(size: px(10.5), weight: .medium))
                .foregroundStyle(Color.orange)
                .lineLimit(1)
                .help("A one-time code, card number or key: Clippy clears it soon. Pin it to keep it.")
        }
        .fixedSize()
    }
}

private struct RowIconButton: View {
    let symbol: String
    let help: String
    let palette: PanelPalette
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: px(11), weight: .medium))
                .frame(width: px(22), height: px(22))
                .background(RoundedRectangle(cornerRadius: px(6)).fill(hovering ? palette.chipFill : Color.clear))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .foregroundStyle(hovering ? Color.primary : palette.secondaryText)
        .onHover { hovering = $0 }
        .help(help)
    }
}

/// Up to three thumbnails fanned out, with the count, for a group.
private struct StackThumbnail: View {
    let item: ClipItem
    let palette: PanelPalette

    var body: some View {
        ZStack(alignment: .bottomTrailing) {
            ForEach((0..<min(3, item.childCount)).reversed(), id: \.self) { i in
                ClipThumbnail(item: item, child: i, size: 32, palette: palette)
                    .overlay(RoundedRectangle(cornerRadius: px(7), style: .continuous).strokeBorder(palette.border, lineWidth: 0.5))
                    .shadow(color: .black.opacity(0.15), radius: 1, y: 1)
                    .offset(x: px(CGFloat(i) * 4 - 4), y: px(CGFloat(-i) * 4 + 4))
            }
            Text("\(item.childCount)")
                .font(.system(size: px(9.5), weight: .bold, design: .rounded))
                .foregroundStyle(.white)
                .padding(.horizontal, px(4))
                .frame(minWidth: px(16), minHeight: px(16))
                .background(Capsule().fill(Color.accentColor))
                .offset(x: px(6), y: px(5))
        }
        .frame(width: px(40), height: px(40))
    }
}

struct ClipThumbnail: View {
    let item: ClipItem
    var child: Int? = nil
    var size: CGFloat = 40
    let palette: PanelPalette

    var body: some View {
        Group {
            switch item.kind {
            case .image:
                if let img = HistoryStore.shared.thumbnail(for: item, child: child) {
                    Image(nsImage: img).resizable().aspectRatio(contentMode: .fill)
                } else { symbol }
            case .file:
                if let img = HistoryStore.shared.thumbnail(for: item, child: child) {
                    Image(nsImage: img).resizable().aspectRatio(contentMode: .fit).padding(px(2))
                } else { symbol }
            case .color:
                RoundedRectangle(cornerRadius: px(8), style: .continuous)
                    .fill(Color(hex: item.title) ?? .gray)
                    .overlay(RoundedRectangle(cornerRadius: px(8), style: .continuous).strokeBorder(palette.border))
            default:
                symbol
            }
        }
        .frame(width: px(size), height: px(size))
        .clipShape(RoundedRectangle(cornerRadius: px(size) * 0.2, style: .continuous))
    }

    private var symbol: some View {
        ZStack {
            RoundedRectangle(cornerRadius: px(8), style: .continuous)
                .fill(item.kind.tint.opacity(palette.isLight ? 0.14 : 0.2))
            Image(systemName: item.kind.symbol)
                .font(.system(size: px(size) * 0.38, weight: .semibold))
                .foregroundStyle(item.kind.tint)
        }
    }
}

enum AppIconCache {
    private static var cache: [String: NSImage] = [:]

    static func icon(for bundleID: String?) -> NSImage? {
        guard let bundleID else { return nil }
        if let cached = cache[bundleID] { return cached }
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) else { return nil }
        let icon = NSWorkspace.shared.icon(forFile: url.path)
        cache[bundleID] = icon
        return icon
    }
}

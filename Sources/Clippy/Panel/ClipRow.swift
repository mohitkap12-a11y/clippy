import SwiftUI
import AppKit

struct ClipRow: View {
    let item: ClipItem
    let index: Int
    let selected: Bool
    let onSelect: () -> Void
    let onPaste: () -> Void
    let onPastePlain: () -> Void
    let onCopy: () -> Void
    let onPin: () -> Void
    let onDelete: () -> Void

    @State private var hovering = false

    var body: some View {
        HStack(spacing: 10) {
            ClipThumbnail(item: item)

            VStack(alignment: .leading, spacing: 3) {
                Text(item.title)
                    .font(.system(size: 13))
                    .lineLimit(item.kind == .text || item.kind == .richText ? 2 : 1)
                    .truncationMode(.tail)
                    .foregroundStyle(.primary)
                HStack(spacing: 5) {
                    if let icon = AppIconCache.icon(for: item.sourceBundleID) {
                        Image(nsImage: icon)
                            .resizable()
                            .frame(width: 12, height: 12)
                    }
                    Text(metaLine)
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }

            Spacer(minLength: 4)

            if hovering {
                HStack(spacing: 2) {
                    RowIconButton(symbol: item.pinned ? "pin.slash" : "pin", help: item.pinned ? "Unpin" : "Pin", action: onPin)
                    RowIconButton(symbol: "trash", help: "Delete", action: onDelete)
                }
            } else if item.pinned {
                Image(systemName: "pin.fill")
                    .font(.system(size: 10))
                    .foregroundStyle(.secondary)
            }

            if index < 9 {
                Text("⌘\(index + 1)")
                    .font(.system(size: 10, weight: .medium, design: .rounded))
                    .foregroundStyle(.tertiary)
                    .frame(width: 22, alignment: .trailing)
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(selected ? Color.accentColor.opacity(0.22) : (hovering ? Color.primary.opacity(0.06) : Color.clear))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .strokeBorder(selected ? Color.accentColor.opacity(0.45) : Color.clear, lineWidth: 1)
        )
        .contentShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        .onHover { hovering = $0 }
        .onTapGesture(count: 2, perform: onPaste)
        .simultaneousGesture(TapGesture().onEnded { onSelect() })
        .contextMenu {
            Button("Paste", action: onPaste)
            if item.plainText != nil, item.kind != .text {
                Button("Paste as Plain Text", action: onPastePlain)
            }
            Button("Copy", action: onCopy)
            Divider()
            Button(item.pinned ? "Unpin" : "Pin", action: onPin)
            Button("Delete", role: .destructive, action: onDelete)
        }
        .animation(.easeOut(duration: 0.1), value: hovering)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityAction(named: "Paste", onPaste)
    }

    private var metaLine: String {
        var parts: [String] = []
        if let name = item.sourceName { parts.append(name) }
        parts.append(Self.relative.localizedString(for: item.date, relativeTo: Date()))
        if let detail = item.detail { parts.append(detail) }
        return parts.joined(separator: " · ")
    }

    private static let relative: RelativeDateTimeFormatter = {
        let f = RelativeDateTimeFormatter()
        f.unitsStyle = .abbreviated
        return f
    }()
}

private struct RowIconButton: View {
    let symbol: String
    let help: String
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 11, weight: .medium))
                .frame(width: 22, height: 22)
                .background(RoundedRectangle(cornerRadius: 6).fill(Color.primary.opacity(hovering ? 0.12 : 0)))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .foregroundStyle(.secondary)
        .onHover { hovering = $0 }
        .help(help)
    }
}

struct ClipThumbnail: View {
    let item: ClipItem

    var body: some View {
        Group {
            switch item.kind {
            case .image:
                if let img = HistoryStore.shared.thumbnail(for: item) {
                    Image(nsImage: img).resizable().aspectRatio(contentMode: .fill)
                } else { symbol }
            case .file:
                if let img = HistoryStore.shared.thumbnail(for: item) {
                    Image(nsImage: img).resizable().aspectRatio(contentMode: .fit).padding(2)
                } else { symbol }
            case .color:
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(Color(hex: item.title) ?? .gray)
                    .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(Color.primary.opacity(0.15)))
            default:
                symbol
            }
        }
        .frame(width: 40, height: 40)
        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
    }

    private var symbol: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(item.kind.tint.opacity(0.15))
            Image(systemName: item.kind.symbol)
                .font(.system(size: 15, weight: .medium))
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

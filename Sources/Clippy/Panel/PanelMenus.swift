import AppKit

/// An NSMenuItem that runs a closure.
final class ClosureMenuItem: NSMenuItem {
    private let handler: () -> Void

    init(_ title: String, enabled: Bool = true, handler: @escaping () -> Void) {
        self.handler = handler
        super.init(title: title, action: enabled ? #selector(run) : nil, keyEquivalent: "")
        target = self
        isEnabled = enabled
    }

    @available(*, unavailable)
    required init(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    @objc private func run() { handler() }
}

/// The ⌘T (Paste As) and ⌘D (Add to Collection) menus of the popup.
enum PanelMenus {
    /// Paste As: one item per transform, with a preview of the result. Items
    /// that don't fit the text (not JSON, no links...) are dimmed.
    static func transformMenu(for item: ClipItem, pastePlain: @escaping () -> Void) -> NSMenu? {
        guard let text = item.transformableText else { return nil }
        let menu = NSMenu(title: "Paste As")
        menu.autoenablesItems = false

        menu.addItem(header("Paste As"))
        if item.kind != .text {
            menu.addItem(ClosureMenuItem("Plain Text", handler: pastePlain))
        }
        for category in TextTransform.Category.allCases {
            menu.addItem(.separator())
            menu.addItem(header(category.title))
            for transform in category.transforms {
                let result = transform.apply(text)
                let usable = result != nil && result != text
                let entry = ClosureMenuItem(transform.title, enabled: usable) {
                    if let result { Paster.paste(text: result) }
                }
                if usable, let result { entry.attributedTitle = titled(transform.title, preview: result) }
                menu.addItem(entry)
            }
        }
        menu.addItem(.separator())
        let counts = TextTransform.counts(text)
        menu.addItem(ClosureMenuItem(counts.summary, enabled: false) {})
        return menu
    }

    /// Add to Collection: a checkmark on the collections the item is in,
    /// then New Collection….
    static func collectionMenu(for item: ClipItem, model: PanelModel, store: HistoryStore = .shared) -> NSMenu {
        let menu = NSMenu(title: "Add to Collection")
        menu.autoenablesItems = false
        menu.addItem(header("Add to Collection"))
        for collection in store.collections {
            let entry = ClosureMenuItem(collection.name) { store.toggleItem(item, in: collection.id) }
            entry.state = item.isIn(collection.id) ? .on : .off
            menu.addItem(entry)
        }
        if !store.collections.isEmpty { menu.addItem(.separator()) }
        menu.addItem(ClosureMenuItem("New Collection…") { model.startNewCollection(adding: item) })
        return menu
    }

    private static func header(_ title: String) -> NSMenuItem {
        NSMenuItem.sectionHeader(title: title)
    }

    /// "UPPERCASE   HELLO WORLD" with the preview dimmed and cut short.
    private static func titled(_ title: String, preview: String) -> NSAttributedString {
        let flat = preview.replacingOccurrences(of: "\n", with: " ⏎ ")
        let short = flat.count > 34 ? String(flat.prefix(33)) + "…" : flat
        let out = NSMutableAttributedString(string: title, attributes: [.font: NSFont.menuFont(ofSize: 0)])
        out.append(NSAttributedString(string: "    " + short, attributes: [
            .font: NSFont.menuFont(ofSize: NSFont.smallSystemFontSize),
            .foregroundColor: NSColor.secondaryLabelColor,
        ]))
        return out
    }
}

import AppKit
import SwiftUI
import Carbon.HIToolbox
import Combine
import Quartz

/// A borderless panel that can take keyboard focus without activating
/// Clippy, so the app you were typing in stays in front and gets the paste.
final class ClipboardPanel: NSPanel {
    init() {
        super.init(
            contentRect: NSRect(x: 0, y: 0, width: PanelMetrics.width, height: PanelMetrics.height),
            styleMask: [.borderless, .nonactivatingPanel, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        isFloatingPanel = true
        level = .popUpMenu
        hidesOnDeactivate = false
        isMovableByWindowBackground = true
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient, .ignoresCycle]
        backgroundColor = .clear
        isOpaque = false
        hasShadow = true
        animationBehavior = .utilityWindow
    }

    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }

    override func resignKey() {
        super.resignKey()
        // Clicking into Quick Look takes focus without meaning "close Clippy".
        DispatchQueue.main.async {
            if PanelController.shared.isPreviewing || NSApp.keyWindow is QLPreviewPanel || self.isKeyWindow { return }
            PanelController.shared.hide()
        }
    }

    // Quick Look asks the key window's responder chain who controls it.
    override func acceptsPreviewPanelControl(_ panel: QLPreviewPanel!) -> Bool { true }

    override func beginPreviewPanelControl(_ panel: QLPreviewPanel!) {
        panel.dataSource = PreviewController.shared
        panel.delegate = PreviewController.shared
    }

    override func endPreviewPanelControl(_ panel: QLPreviewPanel!) {}
}

enum PanelMetrics {
    static var width: CGFloat { (400 * UIScale.factor).rounded() }
    static var height: CGFloat { (500 * UIScale.factor).rounded() }
}

/// Settings → General → Size. Read while the popup draws; changing it
/// rebuilds the popup.
enum UIScale {
    static var factor: CGFloat = 1
}

/// A popup measurement (font size, padding, thumbnail) at the chosen size.
func px(_ value: CGFloat) -> CGFloat { value * UIScale.factor }

final class PanelController {
    static let shared = PanelController()

    let model = PanelModel()
    private var panel: ClipboardPanel?
    private var keyMonitor: Any?
    private var cancellables = Set<AnyCancellable>()
    private(set) var isVisible = false
    /// True while Quick Look is open for the popup.
    private(set) var isPreviewing = false
    /// The app you were in when Clippy opened; it gets the paste.
    private(set) var previousApp: NSRunningApplication?

    init() {
        // Quick Look follows the highlight.
        model.$selection
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                guard let self, PreviewController.isVisible else { return }
                PreviewController.shared.load(item: self.model.selectedItem, child: self.model.selectedRow?.child)
            }
            .store(in: &cancellables)

        // While previewing, Clippy is the active app; clicking another app
        // closes both the preview and the popup.
        NotificationCenter.default.publisher(for: NSApplication.didResignActiveNotification)
            .sink { [weak self] _ in
                guard let self, self.isVisible, self.isPreviewing else { return }
                self.hide()
            }
            .store(in: &cancellables)
    }

    func toggle() {
        isVisible ? hide() : show()
    }

    /// ⌘V mode: the first ⌘V opens Clippy, a second ⌘V pastes the highlighted item.
    func handleCommandV() {
        if isVisible {
            model.pasteSelected(plainText: false)
        } else {
            show()
        }
    }

    func show() {
        let front = NSWorkspace.shared.frontmostApplication
        previousApp = front?.processIdentifier == ProcessInfo.processInfo.processIdentifier ? previousApp : front
        let panel = self.panel ?? makePanel()
        self.panel = panel
        model.reset()
        panel.setFrameOrigin(origin(for: panel.frame.size))
        isVisible = true
        panel.alphaValue = 0
        panel.makeKeyAndOrderFront(nil)
        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = 0.12
            panel.animator().alphaValue = 1
        }
        installKeyMonitor()
    }

    func hide() {
        guard isVisible else { return }
        isVisible = false
        let wasPreviewing = isPreviewing
        isPreviewing = false
        removeKeyMonitor()
        PreviewController.shared.hide()
        panel?.orderOut(nil)
        // Opening Quick Look made Clippy the active app; give focus back.
        if wasPreviewing, NSApp.isActive, !SettingsWindowController.shared.isVisible {
            previousApp?.activate()
        }
    }

    func togglePreview() {
        if isPreviewing {
            closePreview()
        } else {
            PreviewController.shared.load(item: model.selectedItem, child: model.selectedRow?.child)
            guard !PreviewController.shared.urls.isEmpty else { NSSound.beep(); return }
            // Quick Look needs Clippy to be the active app, or it closes at once.
            isPreviewing = true
            NSApp.activate(ignoringOtherApps: true)
            PreviewController.shared.show()
        }
    }

    /// Closes Quick Look and gives the keyboard back to the popup.
    func closePreview() {
        guard isPreviewing else { return }
        isPreviewing = false
        PreviewController.shared.hide()
        if isVisible { panel?.makeKeyAndOrderFront(nil) }
    }

    /// Quick Look was closed with its own close button.
    func previewDidClose() {
        guard isPreviewing else { return }
        isPreviewing = false
        if isVisible { panel?.makeKeyAndOrderFront(nil) }
    }

    /// Keys pressed while Quick Look has focus.
    func handlePreviewKey(_ event: NSEvent) -> Bool {
        handleKey(event) == nil
    }

    // MARK: Menus

    /// ⌘T: Paste As menu for the highlighted item.
    func showTransformMenu() {
        guard let row = model.selectedRow, row.child == nil,
              let menu = PanelMenus.transformMenu(for: row.item, pastePlain: { [weak self] in
                  self?.model.pasteSelected(plainText: true)
              }) else { NSSound.beep(); return }
        popUp(menu)
    }

    /// ⌘D: Add to Collection menu for the highlighted item.
    func showCollectionMenu() {
        guard let item = model.selectedItem else { NSSound.beep(); return }
        popUp(PanelMenus.collectionMenu(for: item, model: model))
    }

    /// Opens a menu under the tab bar, on the left of the popup.
    private func popUp(_ menu: NSMenu) {
        guard let view = panel?.contentView else { return }
        let fromTop = px(92)
        let point = NSPoint(x: 14, y: view.isFlipped ? fromTop : view.bounds.height - fromTop)
        menu.popUp(positioning: nil, at: point, in: view)
    }

    /// Settings → General → Size changed: the next popup is drawn at the new size.
    func applySize() {
        UIScale.factor = Prefs.uiSize.scale
        hide()
        panel?.orderOut(nil)
        panel = nil
    }

    private func makePanel() -> ClipboardPanel {
        let panel = ClipboardPanel()
        let host = NSHostingView(rootView: HistoryView(model: model))
        host.frame = NSRect(x: 0, y: 0, width: PanelMetrics.width, height: PanelMetrics.height)
        panel.contentView = host
        return panel
    }

    // MARK: Position

    private func origin(for size: NSSize) -> NSPoint {
        var anchor = NSEvent.mouseLocation
        var caret: NSRect?
        switch Prefs.popupPosition {
        case .caret:
            caret = CaretLocator.caretRect()
            if let caret { anchor = NSPoint(x: caret.minX, y: caret.minY) }
        case .mouse:
            break
        case .center:
            let screen = NSScreen.screens.first { NSMouseInRect(anchor, $0.frame, false) } ?? NSScreen.main
            if let vf = screen?.visibleFrame {
                return NSPoint(x: vf.midX - size.width / 2, y: vf.midY - size.height / 2 + vf.height * 0.08)
            }
        }

        let screen = NSScreen.screens.first { NSMouseInRect(anchor, $0.frame, false) } ?? NSScreen.main
        guard let vf = screen?.visibleFrame else { return anchor }

        var origin = NSPoint(x: anchor.x - 12, y: anchor.y - size.height - 6)
        if origin.y < vf.minY {
            // Not enough room below: open above the caret or pointer instead.
            origin.y = (caret?.maxY ?? anchor.y) + 6
        }
        origin.x = min(max(origin.x, vf.minX + 8), vf.maxX - size.width - 8)
        origin.y = min(max(origin.y, vf.minY + 8), vf.maxY - size.height - 8)
        return origin
    }

    // MARK: Keyboard

    private func installKeyMonitor() {
        removeKeyMonitor()
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self, self.isVisible,
                  event.window === self.panel || event.window is QLPreviewPanel else { return event }
            return self.handleKey(event)
        }
    }

    private func removeKeyMonitor() {
        if let keyMonitor { NSEvent.removeMonitor(keyMonitor) }
        keyMonitor = nil
    }

    private func handleKey(_ event: NSEvent) -> NSEvent? {
        let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
        let cmd = flags.contains(.command)
        let shift = flags.contains(.shift)

        // Typing a collection name: the field gets every key but ↩ and esc.
        if model.naming != nil {
            switch Int(event.keyCode) {
            case kVK_Escape: model.cancelNaming(); model.focusToken += 1; return nil
            case kVK_Return, kVK_ANSI_KeypadEnter: model.commitNaming(); model.focusToken += 1; return nil
            default: return event
            }
        }

        switch Int(event.keyCode) {
        case kVK_Escape:
            if isPreviewing {
                closePreview()
            } else {
                hide()
            }
            return nil
        case kVK_Space where model.query.isEmpty && !cmd:
            togglePreview()
            return nil
        case kVK_ANSI_Y where cmd:
            togglePreview()
            return nil
        case kVK_RightArrow where !cmd:
            return model.expandSelected() ? nil : event
        case kVK_LeftArrow where !cmd:
            return model.collapseSelected() ? nil : event
        case kVK_ANSI_O where cmd:
            model.openSelected()
            return nil
        case kVK_Return, kVK_ANSI_KeypadEnter:
            model.pasteSelected(plainText: shift)
            return nil
        case kVK_DownArrow:
            model.move(by: 1)
            return nil
        case kVK_UpArrow:
            model.move(by: -1)
            return nil
        case kVK_Tab:
            model.cycleFilter(by: shift ? -1 : 1)
            return nil
        case kVK_Delete where cmd:
            model.deleteSelected()
            return nil
        case kVK_ANSI_P where cmd:
            model.togglePinSelected()
            return nil
        case kVK_ANSI_T where cmd:
            showTransformMenu()
            return nil
        case kVK_ANSI_D where cmd:
            showCollectionMenu()
            return nil
        case kVK_ANSI_W where cmd:
            hide()
            return nil
        case kVK_ANSI_Comma where cmd:
            SettingsWindowController.shared.show()
            return nil
        default:
            if cmd, let ch = event.charactersIgnoringModifiers, let n = Int(ch), (1...9).contains(n) {
                model.paste(at: n - 1)
                return nil
            }
            return event
        }
    }
}

/// Finds the text cursor in the front app through the Accessibility API, so
/// the popup can open right where you are typing, like Windows' Win+V.
enum CaretLocator {
    static func caretRect() -> NSRect? {
        guard Permissions.accessibilityGranted else { return nil }
        let system = AXUIElementCreateSystemWide()

        var focusedRef: CFTypeRef?
        guard AXUIElementCopyAttributeValue(system, kAXFocusedUIElementAttribute as CFString, &focusedRef) == .success,
              let focusedRef, CFGetTypeID(focusedRef) == AXUIElementGetTypeID() else { return nil }
        let element = focusedRef as! AXUIElement

        var rangeRef: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, kAXSelectedTextRangeAttribute as CFString, &rangeRef) == .success,
              let rangeRef else { return nil }

        var boundsRef: CFTypeRef?
        guard AXUIElementCopyParameterizedAttributeValue(
            element, kAXBoundsForRangeParameterizedAttribute as CFString, rangeRef, &boundsRef
        ) == .success, let boundsRef, CFGetTypeID(boundsRef) == AXValueGetTypeID() else { return nil }

        var rect = CGRect.zero
        guard AXValueGetValue(boundsRef as! AXValue, .cgRect, &rect), rect.height > 0 else { return nil }

        // Accessibility uses top-left screen coordinates; AppKit uses bottom-left.
        let primaryHeight = NSScreen.screens.first?.frame.height ?? 0
        return NSRect(x: rect.minX, y: primaryHeight - rect.maxY, width: max(rect.width, 1), height: rect.height)
    }
}

import AppKit
import SwiftUI
import Carbon.HIToolbox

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
        PanelController.shared.hide()
    }
}

enum PanelMetrics {
    static let width: CGFloat = 400
    static let height: CGFloat = 500
}

final class PanelController {
    static let shared = PanelController()

    let model = PanelModel()
    private var panel: ClipboardPanel?
    private var keyMonitor: Any?
    private(set) var isVisible = false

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
        removeKeyMonitor()
        panel?.orderOut(nil)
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
            guard let self, self.isVisible, event.window === self.panel else { return event }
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

        switch Int(event.keyCode) {
        case kVK_Escape:
            hide()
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

import AppKit
import Carbon.HIToolbox

/// "⌘V mode": an event tap that swallows every physical ⌘V and opens Clippy
/// instead. ⌘V events that Clippy itself posts carry a marker and pass
/// through, so pasting still works. Needs Accessibility access.
final class CommandVInterceptor {
    static let shared = CommandVInterceptor()

    var onCommandV: (() -> Void)?
    fileprivate var tap: CFMachPort?
    private var runLoopSource: CFRunLoopSource?

    var isRunning: Bool { tap != nil }

    @discardableResult
    func start() -> Bool {
        if tap != nil { return true }
        guard Permissions.accessibilityGranted else { return false }

        let mask = CGEventMask(1 << CGEventType.keyDown.rawValue)
        guard let tap = CGEvent.tapCreate(
            tap: .cgSessionEventTap,
            place: .headInsertEventTap,
            options: .defaultTap,
            eventsOfInterest: mask,
            callback: commandVTapCallback,
            userInfo: nil
        ) else { return false }

        let source = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, tap, 0)
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        CGEvent.tapEnable(tap: tap, enable: true)
        self.tap = tap
        self.runLoopSource = source
        return true
    }

    func stop() {
        if let tap { CGEvent.tapEnable(tap: tap, enable: false) }
        if let runLoopSource { CFRunLoopRemoveSource(CFRunLoopGetMain(), runLoopSource, .commonModes) }
        tap = nil
        runLoopSource = nil
    }
}

private func commandVTapCallback(
    proxy: CGEventTapProxy, type: CGEventType, event: CGEvent, refcon: UnsafeMutableRawPointer?
) -> Unmanaged<CGEvent>? {
    if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
        if let tap = CommandVInterceptor.shared.tap { CGEvent.tapEnable(tap: tap, enable: true) }
        return Unmanaged.passUnretained(event)
    }
    guard type == .keyDown else { return Unmanaged.passUnretained(event) }
    if event.getIntegerValueField(.eventSourceUserData) == Paster.syntheticMarker {
        return Unmanaged.passUnretained(event)
    }

    let keyCode = event.getIntegerValueField(.keyboardEventKeycode)
    let mods = event.flags.intersection([.maskCommand, .maskShift, .maskAlternate, .maskControl])
    guard keyCode == Int64(kVK_ANSI_V), mods == .maskCommand else {
        return Unmanaged.passUnretained(event)
    }
    if event.getIntegerValueField(.keyboardEventAutorepeat) == 0 {
        DispatchQueue.main.async { CommandVInterceptor.shared.onCommandV?() }
    }
    return nil
}

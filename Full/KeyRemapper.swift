import Cocoa
import Carbon.HIToolbox

struct Shortcut {
    private var held = false

    // False consumes a repeat from an already mapped press after modifiers change.
    mutating func apply(_ event: CGEvent, type: CGEventType, active: Bool) -> Bool {
        guard event.getIntegerValueField(.keyboardEventKeycode) == kVK_ANSI_P else { return true }
        if type == .keyDown {
            let modifiers: CGEventFlags = [.maskCommand, .maskShift, .maskAlternate, .maskControl, .maskSecondaryFn]
            let exact = active && event.flags.intersection(modifiers) == [.maskCommand, .maskShift]
            if event.getIntegerValueField(.keyboardEventAutorepeat) == 0 { held = exact }
            if held && !exact { return false }
        }
        defer { if type == .keyUp { held = false } }
        guard held else { return true }
        event.setIntegerValueField(.keyboardEventKeycode, value: Int64(kVK_ANSI_K))
        event.flags.remove(.maskShift)
        var character: UniChar = event.flags.contains(.maskAlphaShift) ? 75 : 107
        event.keyboardSetUnicodeString(stringLength: 1, unicodeString: &character)
        return true
    }
}

protocol ShortcutTargeting {
    var paused: Bool { get }
    func resetPause()
    func setTarget(_ target: pid_t?) -> Bool
}

final class KeyRemapper: ShortcutTargeting {
    private var tap: CFMachPort?
    private var shortcut = Shortcut()
    private var pid: pid_t?
    private(set) var paused = false

    func resetPause() { paused = false }

    func setTarget(_ target: pid_t?) -> Bool {
        if target != nil && paused { return false }
        if target == pid, let tap, CFMachPortIsValid(tap) { return CGEvent.tapIsEnabled(tap: tap) }
        if let tap { CFMachPortInvalidate(tap) }
        tap = nil
        pid = nil
        shortcut = Shortcut()
        guard let target else { return true }
        let mask = (1 << CGEventType.keyDown.rawValue) | (1 << CGEventType.keyUp.rawValue)
        guard let port = CGEvent.tapCreateForPid(pid: target, place: .headInsertEventTap,
            options: .defaultTap, eventsOfInterest: CGEventMask(mask), callback: { _, type, event, context in
                let owner = Unmanaged<KeyRemapper>.fromOpaque(context!).takeUnretainedValue()
                if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
                    owner.shortcut = Shortcut()
                    if type == .tapDisabledByUserInput { owner.paused = true }
                    else if !owner.paused, let tap = owner.tap { CGEvent.tapEnable(tap: tap, enable: true) }
                } else {
                    let pass = owner.shortcut.apply(event, type: type,
                        active: NSWorkspace.shared.frontmostApplication?.processIdentifier == owner.pid)
                    if !pass { return nil }
                }
                return Unmanaged.passUnretained(event)
            }, userInfo: Unmanaged.passUnretained(self).toOpaque()) else { return false }
        tap = port
        pid = target
        CFRunLoopAddSource(CFRunLoopGetMain(), CFMachPortCreateRunLoopSource(nil, port, 0), .commonModes)
        CGEvent.tapEnable(tap: port, enable: true)
        return CGEvent.tapIsEnabled(tap: port)
    }

    deinit { if let tap { CFMachPortInvalidate(tap) } }
}

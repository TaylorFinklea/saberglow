import Cocoa
import Carbon.HIToolbox

struct Mappings: Equatable {
    var palette = false
    var hyperK = false
    var enabled: Bool { palette || hyperK }
}

struct Shortcut {
    private var holdingP = false
    private var holdingK = false

    // Decide once from the physical key. A rewritten P never goes through the K rule.
    mutating func apply(_ event: CGEvent, type: CGEventType, active: Bool, mappings: Mappings) -> Bool {
        let code = event.getIntegerValueField(.keyboardEventKeycode)
        let isP = code == kVK_ANSI_P
        guard isP || code == kVK_ANSI_K else { return true }
        let modifiers: CGEventFlags = [.maskCommand, .maskShift, .maskAlternate, .maskControl, .maskSecondaryFn]
        if type == .keyDown {
            let required: CGEventFlags = isP ? [.maskCommand, .maskShift] : .maskCommand
            let exact = active && (isP ? mappings.palette : mappings.hyperK)
                && event.flags.intersection(modifiers) == required
            if event.getIntegerValueField(.keyboardEventAutorepeat) == 0 {
                if isP { holdingP = exact } else { holdingK = exact }
            } else if (isP ? holdingP : holdingK) && !exact {
                return false
            }
        }
        guard isP ? holdingP : holdingK else { return true }
        if type == .keyUp {
            if isP { holdingP = false } else { holdingK = false }
        }
        if isP {
            event.setIntegerValueField(.keyboardEventKeycode, value: Int64(kVK_ANSI_K))
            event.flags.remove(.maskShift)
            var character: UniChar = event.flags.contains(.maskAlphaShift) ? 75 : 107
            event.keyboardSetUnicodeString(stringLength: 1, unicodeString: &character)
        } else {
            event.flags = event.flags.subtracting(modifiers).union([.maskCommand, .maskControl, .maskAlternate, .maskShift])
            // Discard any cached text so AppKit derives native Hyper K characters.
            var empty: UniChar = 0
            event.keyboardSetUnicodeString(stringLength: 0, unicodeString: &empty)
        }
        return true
    }
}

protocol ShortcutTargeting {
    var paused: Bool { get }
    func resetPause()
    func setTarget(_ target: pid_t?, mappings: Mappings) -> Bool
}

final class KeyRemapper: ShortcutTargeting {
    private var tap: CFMachPort?
    private var shortcut = Shortcut()
    private var mappings = Mappings()
    private var pid: pid_t?
    private(set) var paused = false

    func resetPause() { paused = false }

    func setTarget(_ target: pid_t?, mappings: Mappings) -> Bool {
        if target != nil && paused { return false }
        self.mappings = mappings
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
                        active: NSWorkspace.shared.frontmostApplication?.processIdentifier == owner.pid,
                        mappings: owner.mappings)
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

import Cocoa

// Confined to the sampling queue. Never descend into page content or request strings from tabs.
struct ScanCursor {
    private var next = 0

    mutating func find<T>(_ values: [T], before deadline: TimeInterval,
                          clock: () -> TimeInterval = { ProcessInfo.processInfo.systemUptime },
                          matches: (T) -> Bool) -> T? {
        for _ in values.indices {
            if clock() >= deadline { return nil }
            next %= values.count
            let candidate = values[next]
            next += 1
            if matches(candidate) { return candidate }
        }
        return nil
    }
}

final class Reader {
    private var cursor = ScanCursor()
    private let app: AXUIElement
    private let system = AXUIElementCreateSystemWide()
    private var last: AXUIElement?

    init(pid: pid_t) {
        app = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(system, 0.15)
    }

    private func get(_ element: AXUIElement, _ name: String) -> CFTypeRef? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, name as CFString, &value) == .success else { return nil }
        return value
    }

    private func children(_ element: AXUIElement) -> [AXUIElement] {
        get(element, "AXChildren") as? [AXUIElement] ?? []
    }

    private func frame(_ element: AXUIElement) -> CGRect? {
        var rect = CGRect.zero
        guard let value = get(element, "AXFrame"), CFGetTypeID(value) == AXValueGetTypeID(),
              AXValueGetValue(value as! AXValue, .cgRect, &rect), !rect.isEmpty else { return nil }
        return rect
    }

    private func selected(_ tab: AXUIElement) -> Bool {
        (get(tab, "AXValue") as? NSNumber)?.intValue == 1
    }

    enum Hit { case tab, sidebar, other }

    // AXVisibleChildren also includes rows underneath pinned tabs.
    private func hit(_ tab: AXUIElement, sidebar: AXUIElement, x: CGFloat, y: CGFloat) -> Hit {
        var hit: AXUIElement?
        guard AXUIElementCopyElementAtPosition(system, Float(x), Float(y), &hit) == .success,
              let hit else { return .other }
        if CFEqual(hit, tab) { return .tab }
        if CFEqual(hit, sidebar) { return .sidebar }
        guard let parent = get(hit, "AXParent"), CFEqual(parent, tab) else { return .other }
        return .tab
    }

    static func visibleFrame(_ rect: CGRect, hit: (CGFloat) -> Hit) -> CGRect? {
        guard hit(rect.midY) == .tab, hit(rect.minY + 2) == .tab else { return nil }
        switch hit(rect.maxY - 2) {
        case .tab: return rect
        case .other: return nil
        case .sidebar:
            // Safari includes 4 pt of group spacing in the last tab's 40 pt AX row.
            guard rect.height == 40, hit(rect.maxY - 6) == .tab else { return nil }
            return CGRect(x: rect.minX, y: rect.minY, width: rect.width, height: 36)
        }
    }

    func sample() -> Placement? {
        let deadline = ProcessInfo.processInfo.systemUptime + 0.18
        guard let focused = get(app, "AXFocusedWindow"), CFGetTypeID(focused) == AXUIElementGetTypeID()
        else { return nil }
        let window = focused as! AXUIElement
        guard get(window, "AXMinimized") as? Bool != true,
              let bounds = frame(window),
              let split = children(window).first(where: { get($0, "AXRole") as? String == "AXSplitGroup" }),
              let list = children(split).first(where: { get($0, "AXRole") as? String == "AXOpaqueProviderGroup" }),
              let box = frame(list), box.height > bounds.height * 0.5, box.width < bounds.width * 0.85
        else { return nil }
        let tabs = children(list)
        if let last, tabs.contains(last), selected(last) {
            return placement(last, sidebar: list, rail: box.intersection(bounds))
        }
        last = cursor.find(tabs, before: deadline) { get($0, "AXSubrole") as? String == "AXTabButton" && selected($0) }
        return last.flatMap { placement($0, sidebar: list, rail: box.intersection(bounds)) }
    }

    private func placement(_ tab: AXUIElement, sidebar: AXUIElement, rail: CGRect) -> Placement? {
        guard let rect = frame(tab), rail.contains(rect) else { return nil }
        let visible = Self.visibleFrame(rect) { y in
            hit(tab, sidebar: sidebar, x: rect.midX, y: y)
        }
        return visible.map { Placement(tab: $0, rail: rail) }
    }
}

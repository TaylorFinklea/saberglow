import AppKit

final class Overlay: NSPanel {
    private let mark = MarkView()
    private var previous: CGRect?

    init() {
        super.init(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel],
                   backing: .buffered, defer: false)
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        ignoresMouseEvents = true
        hidesOnDeactivate = false
        isFloatingPanel = false
        level = .init(rawValue: NSWindow.Level.normal.rawValue + 1)
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle, .transient]
        animationBehavior = .none
        contentView = mark
        mark.setAccessibilityElement(false)
    }

    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect { frameRect }

    func show(_ placement: Placement?, style: Style) {
        guard let top = NSScreen.screens.first?.frame.maxY,
              let target = placement?.panelFrame(primaryTop: top, padding: style.padding),
              NSScreen.screens.contains(where: { $0.frame.intersects(target) }) else {
            if isVisible { orderOut(nil) }
            previous = nil
            return
        }
        if previous != target {
            setFrame(target, display: false)
            previous = target
        }
        if mark.style != style { mark.style = style }
        if !isVisible { orderFrontRegardless() }
    }
}

private final class MarkView: NSView {
    var style = Style() { didSet { needsDisplay = true } }
    override func draw(_ dirtyRect: NSRect) {
        NSColor.clear.setFill()
        bounds.fill(using: .copy)
        let color = style.color
        let inset = style.mark == .strip ? 0 : style.width / 2
        let radius = max(0, style.radius - inset)
        let path = NSBezierPath(roundedRect: bounds.insetBy(dx: inset, dy: inset),
                                xRadius: radius, yRadius: radius)
        if style.tint {
            color.withAlphaComponent(0.1).setFill()
            path.fill()
        }
        color.set()
        if style.mark != .strip {
            path.lineWidth = style.width
            path.stroke()
        }
        if style.mark != .outline {
            let gap = min(bounds.height / 4, max(3, style.radius * 0.75))
            let bar = NSRect(x: 0, y: gap, width: style.strip, height: bounds.height - 2 * gap)
            NSBezierPath(roundedRect: bar, xRadius: style.strip/2, yRadius: style.strip/2).fill()
        }
    }
}

import AppKit

enum Mark: String, CaseIterable, Codable {
    case both = "Both", outline = "Outline", strip = "Strip"
}

struct Style: Codable, Equatable {
    var mark = Mark.both
    var width = 2.0
    var strip = 3.0
    var radius = 8.0
    var padding = 2.0
    var tint = false
    var rgb = 0xFF4FD8

    var color: NSColor {
        get { NSColor(srgbRed: Double(rgb >> 16 & 255)/255,
                      green: Double(rgb >> 8 & 255)/255,
                      blue: Double(rgb & 255)/255, alpha: 1) }
        set {
            guard let c = newValue.usingColorSpace(.sRGB) else { return }
            rgb = [c.redComponent, c.greenComponent, c.blueComponent]
                .reduce(0) { ($0 << 8) | Int((255 * min(1, max(0, $1))).rounded()) }
        }
    }

    static func load(_ defaults: UserDefaults = .standard) -> Style {
        guard let data = defaults.data(forKey: "style"),
              let value = try? JSONDecoder().decode(Style.self, from: data) else { return Style() }
        return value
    }

    func save(_ defaults: UserDefaults = .standard) {
        defaults.set(try? JSONEncoder().encode(self), forKey: "style")
    }
}

struct Placement: Equatable {
    let tab: CGRect
    let rail: CGRect

    func panelFrame(primaryTop: CGFloat, padding: CGFloat) -> CGRect? {
        guard tab.width >= 12, tab.height >= 12, rail.contains(tab) else { return nil }
        let rect = tab.insetBy(dx: -padding, dy: -padding).intersection(rail)
        return CGRect(x: rect.minX, y: primaryTop - rect.maxY, width: rect.width, height: rect.height)
    }
}

import SwiftUI
import ServiceManagement

private enum AppIdentity {
    static let name = Bundle.main.object(forInfoDictionaryKey: "CFBundleName") as? String
        ?? Bundle.main.bundleURL.deletingPathExtension().lastPathComponent

    #if REMAPPER
    static let menuIcon = Image(systemName: "command.square")
    #else
    static let menuIcon: Image = {
        let image = NSImage(size: NSSize(width: 18, height: 18), flipped: false) { _ in
            NSColor.black.set()
            for y in [1, 15] {
                NSBezierPath(roundedRect: NSRect(x: 3, y: y, width: 12, height: 2),
                             xRadius: 1, yRadius: 1).fill()
            }
            let row = NSBezierPath(roundedRect: NSRect(x: 1.75, y: 5.75, width: 14.5, height: 6.5),
                                   xRadius: 2, yRadius: 2)
            row.lineWidth = 1.5
            row.stroke()
            NSBezierPath(roundedRect: NSRect(x: 4, y: 7.5, width: 2, height: 3),
                         xRadius: 1, yRadius: 1).fill()
            return true
        }
        image.isTemplate = true
        return Image(nsImage: image).renderingMode(.template)
    }()
    #endif

    static let icon: Image = {
        guard let file = Bundle.main.object(forInfoDictionaryKey: "CFBundleIconFile") as? String,
              let url = Bundle.main.url(forResource: file, withExtension: nil),
              let image = NSImage(contentsOf: url) else {
            return Image(systemName: "sidebar.left")
        }
        image.isTemplate = false
        return Image(nsImage: image).renderingMode(.original)
    }()
}

@main
struct TabApp: App {
    @StateObject private var controller = Controller()
    var body: some Scene {
        MenuBarExtra {
            SettingsPanel(model: controller)
        } label: {
            AppIdentity.menuIcon.accessibilityLabel(Text(AppIdentity.name))
        }.menuBarExtraStyle(.window)
    }
}

struct SettingsPanel: View {
    @ObservedObject var model: Controller
    private let pink = Color(red: 1, green: 79/255, blue: 216/255)
    private let pale = Color(red: 216/255, green: 220/255, blue: 240/255)
    private var accent: Color { Color(nsColor: model.style.color) }

    var body: some View {
        VStack(alignment: .leading, spacing: 13) {
            HStack {
                AppIdentity.icon.resizable().interpolation(.high)
                    .frame(width: 28, height: 28).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(AppIdentity.name)
                        .font(.headline)
                    Text(model.status).font(.caption).foregroundStyle(pale.opacity(0.8))
                }
                Spacer()
                Button("Quit") { NSApp.terminate(nil) }.buttonStyle(.plain)
            }
            if !model.trusted {
                #if REMAPPER
                Text("Allow Accessibility for Safari highlighting and enabled shortcuts.").font(.callout)
                #else
                Text("Allow Accessibility to locate the selected Safari tab.").font(.callout)
                #endif
                Button("Open Accessibility Settings") {
                    NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")!)
                }
            }
            Toggle("Highlight active tab", isOn: $model.enabled)
            #if REMAPPER
            Toggle("Safari     ⇧⌘P  →  ⌘K", isOn: $model.remap)
            Toggle("Safari     ⌘K  →  ⌃⌥⇧⌘K", isOn: $model.safariHyperK)
            Toggle("Slack     ⇧⌘P  →  ⌘K", isOn: $model.slackRemap)
            Toggle("Slack     ⌘K  →  ⌃⌥⇧⌘K", isOn: $model.slackHyperK)
            if model.shortcutPaused {
                Text("All shortcuts paused.").foregroundStyle(.orange)
                Button("Resume Shortcuts") { model.resumeShortcuts() }
            } else if !model.failedApps.isEmpty {
                Text("Shortcut unavailable in \(model.failedApps.sorted().joined(separator: ", ")). Check Accessibility and device policy.").foregroundStyle(.orange)
            }
            #endif
            Divider()
            HStack {
                Label("Selected tab", systemImage: "safari")
                Spacer()
                Image(systemName: "xmark").font(.caption)
            }
            .padding(.horizontal, 12).frame(height: 36)
            .background(RoundedRectangle(cornerRadius: 7).fill(.white.opacity(0.08)))
            .padding(model.style.padding)
            .background(RoundedRectangle(cornerRadius: model.style.radius).fill(accent.opacity(model.style.tint ? 0.1 : 0)))
            .overlay {
                if model.style.mark != .strip {
                    RoundedRectangle(cornerRadius: model.style.radius).strokeBorder(accent, lineWidth: model.style.width)
                }
            }
            .overlay(alignment: .leading) {
                if model.style.mark != .outline {
                    Capsule().fill(accent).frame(width: model.style.strip).padding(.vertical, 6)
                }
            }
            Picker("Style", selection: $model.style.mark) {
                ForEach(Mark.allCases, id: \.self) { Text($0.rawValue).tag($0) }
            }.pickerStyle(.segmented).labelsHidden()
            ColorPicker("Highlight color", selection: Binding(get: { accent }, set: {
                model.style.color = NSColor($0)
            }), supportsOpacity: false)
            slider("Outline", $model.style.width, 1...6)
            slider("Accent strip", $model.style.strip, 1...8)
            slider("Corners", $model.style.radius, 0...18)
            slider("Padding", $model.style.padding, 0...6)
            Toggle("10% background tint", isOn: $model.style.tint)
            Divider()
            Toggle("Launch at login", isOn: Binding(get: {
                model.login == .enabled || model.login == .requiresApproval
            }, set: model.setLogin))
            if model.login == .requiresApproval {
                Button("Approve in Login Items") { SMAppService.openSystemSettingsLoginItems() }
            }
            if let error = model.loginError { Text(error).font(.caption).foregroundStyle(.orange) }
            Button("Restore Style Defaults") { model.style = Style() }.frame(maxWidth: .infinity)
        }
        .toggleStyle(.switch).controlSize(.small).tint(pink)
        .padding(18).frame(width: 320)
        .foregroundStyle(pale).background(Color(red: 13/255, green: 13/255, blue: 21/255))
        .environment(\.colorScheme, .dark)
    }

    private func slider(_ label: String, _ value: Binding<Double>, _ range: ClosedRange<Double>) -> some View {
        HStack {
            Text(label).frame(width: 78, alignment: .leading).accessibilityHidden(true)
            Slider(value: value, in: range, step: 1) { Text(label) }.labelsHidden()
            Text("\(Int(value.wrappedValue)) pt").monospacedDigit().frame(width: 36, alignment: .trailing)
        }
    }
}

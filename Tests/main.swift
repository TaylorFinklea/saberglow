import Cocoa
import Carbon.HIToolbox

var checks = 0
func expect(_ result: Bool, _ label: String) {
    precondition(result, label)
    checks += 1
}
let name = "SafariTest." + UUID().uuidString
let defaults = UserDefaults(suiteName: name)!
defer { defaults.removePersistentDomain(forName: name) }
var style = Style.load(defaults)
expect(style.mark == .outline && !style.tint && style.rgb == 0xFF4FD8, "palette")
expect([style.width, style.strip, style.radius, style.padding] == [2,3,18,0], "geometry")
var previous = Style()
previous.mark = .both
previous.radius = 8
previous.padding = 2
previous.save(defaults)
expect(Style.load(defaults) == previous, "preserve saved legacy appearance")
style.color = .green
style.mark = .strip
style.tint = true
style.save(defaults)
expect(Style.load(defaults) == style, "restore user style")
Style().save(defaults)
expect(Style.load(defaults) == Style(), "reset")
defaults.set(Data([0]), forKey: "style")
expect(Style.load(defaults) == Style(), "decode error")

for (x,y,width) in [(18,572,36),(-1300,-250,244),(2200,1600,36)] {
    let tab = CGRect(x:x,y:y,width:width,height:36)
    let p = Placement(tab:tab, rail:tab.insetBy(dx:-8,dy:-60))
    expect(p.panelFrame(primaryTop:1440,padding:2) == CGRect(x:x-2,y:1440-y-38,width:width+4,height:40), "screen flip")
    expect(Placement(tab:tab,rail:tab.offsetBy(dx:0,dy:8)).panelFrame(primaryTop:1440,padding:2) == nil,"occluded")
    expect(Placement(tab:tab,rail:tab.offsetBy(dx:0,dy:100)).panelFrame(primaryTop:1440,padding:2) == nil,"hidden")
}
for width: CGFloat in [36, 333] {
    let row = CGRect(x: 18, y: -100, width: width, height: 40)
    let face = CGRect(x: 18, y: -100, width: width, height: 36)
    expect(Reader.visibleFrame(row, ordinary: { 36 }) { $0 >= face.maxY ? .sidebar : .tab } == face, "group end")
    expect(Reader.visibleFrame(row, ordinary: { 36 }) { _ in .tab } == row, "full group header")
    expect(Reader.visibleFrame(face, ordinary: { nil }) { _ in .tab } == face, "ordinary tab")
    expect(Reader.visibleFrame(face, ordinary: { nil }) { $0 >= face.maxY - 2 ? .sidebar : .tab } == nil, "clipped normal row")
    expect(Reader.visibleFrame(row, ordinary: { 36 }) { $0 >= face.maxY ? .other : .tab } == nil, "covered group end")
    expect(Reader.visibleFrame(row, ordinary: { 36 }) { $0 >= face.maxY - 2 ? .sidebar : .tab } == nil, "hidden edge")
    expect(Reader.visibleFrame(row, ordinary: { nil }) { $0 >= face.maxY ? .sidebar : .tab } == face, "known group end")
    let tall = CGRect(x: 18, y: -100, width: width, height: 50)
    expect(Reader.visibleFrame(tall, ordinary: { 44 }) { $0 >= tall.minY + 44 ? .sidebar : .tab }?.height == 44,
           "group end at another size")
    expect(Reader.visibleFrame(tall, ordinary: { 44 }) { $0 >= tall.minY + 47 ? .sidebar : .tab } == nil,
           "clipped tab at another size")
    expect(Reader.visibleFrame(tall, ordinary: { nil }) { $0 >= tall.minY + 44 ? .sidebar : .tab } == nil,
           "unknown spacing")
    for y in [row.minY + 2, row.midY, face.maxY - 2] {
        expect(Reader.visibleFrame(row, ordinary: { 36 }) { $0 == y ? .other : ($0 >= face.maxY ? .sidebar : .tab) } == nil,
               "obscured group tab")
    }
}
for (key, changed) in [("tint", nil), ("mark", "Future")] as [(String, String?)] {
    var custom = Style()
    custom.width = 5
    custom.rgb = 0x00FF00
    var saved = try! JSONSerialization.jsonObject(with: JSONEncoder().encode(custom)) as! [String: Any]
    saved[key] = changed
    defaults.set(try! JSONSerialization.data(withJSONObject: saved), forKey: "style")
    expect(Style.load(defaults) == custom, "keep other fields without a readable \(key)")
}
expect(Set(SampleState.notifications) == ["AXFocusedWindowChanged", "AXWindowMoved",
    "AXWindowResized", "AXSelectedChildrenChanged", "AXSelectedRowsChanged"], "tab and geometry notifications")
var sample = SampleState.reading
sample.invalidate()
sample.invalidate()
expect(!sample.finish(elapsed: 0.01) && sample == .idle, "discard superseded tab read")
sample = .reading
expect(sample.finish(elapsed: 0.01) && sample == .idle, "accept fresh tab read")

sample = .reading
sample.invalidate(motionOnly: true)
expect(sample.finish(elapsed: 0.01), "fast geometry update during drag")
sample = .reading
sample.invalidate(motionOnly: true)
expect(!sample.finish(elapsed: 0.05), "discard stale drag geometry")
sample = .reading
sample.invalidate()
sample.invalidate(motionOnly: true)
expect(!sample.finish(elapsed: 0.01), "motion cannot override a selection change")
var cursor = ScanCursor()
var elapsed = 0.0
let first = cursor.find([1,2,3], before: 0.18, clock: { elapsed }) { value in
    elapsed += 0.15
    return value == 3
}
expect(first == nil && elapsed == 0.3, "bound slow discovery")
expect(cursor.find([1,2,3], before: 0.48, clock: { elapsed }) { $0 == 3 } == 3, "resume discovery")
let combo: CGEventFlags = [.maskCommand, .maskShift]
var rule = Shortcut()
var mappings = Mappings(palette: true)
let hyper: CGEventFlags = [.maskCommand, .maskControl, .maskAlternate, .maskShift]
func key(_ code: Int, _ flags: CGEventFlags, down: Bool = true, active: Bool = true,
         repeating: Bool = false, mapped: Bool = false, hyperK: Bool = false, suppress: Bool = false) {
    let event = CGEvent(keyboardEventSource:nil,virtualKey:CGKeyCode(code),keyDown:down)!
    event.flags = flags
    var original: UniChar = 112
    event.keyboardSetUnicodeString(stringLength: 1, unicodeString: &original)
    event.setIntegerValueField(.keyboardEventAutorepeat, value:repeating ? 1 : 0)
    let pass = rule.apply(event, type:down ? .keyDown : .keyUp, active:active, mappings:mappings)
    expect(event.getIntegerValueField(.keyboardEventKeycode) == Int64(mapped ? kVK_ANSI_K : code), "key code")
    expect(pass != suppress, "repeat filtering")
    var actual: UniChar = 0
    var count = 0
    event.keyboardGetUnicodeString(maxStringLength: 1, actualStringLength: &count, unicodeString: &actual)
    if hyperK {
        let native = CGEvent(keyboardEventSource: nil, virtualKey: CGKeyCode(kVK_ANSI_K), keyDown: down)!
        native.flags = hyper.union(flags.intersection(.maskAlphaShift))
        let expected = NSEvent(cgEvent: native)!
        let rewritten = NSEvent(cgEvent: event)!
        expect(rewritten.characters == expected.characters &&
               rewritten.charactersIgnoringModifiers == expected.charactersIgnoringModifiers, "native Hyper K characters")
    } else {
        expect(actual == (mapped ? (flags.contains(.maskAlphaShift) ? 75 : 107) : 112), "characters")
    }
    expect(event.flags == (hyperK ? hyper.union(flags.intersection(.maskAlphaShift)) : mapped ? flags.subtracting(.maskShift) : flags), "flags")
}
key(kVK_ANSI_P, combo, active:false)
key(kVK_ANSI_K, combo)
for extra: CGEventFlags in [.maskControl,.maskAlternate,.maskSecondaryFn] { key(kVK_ANSI_P,combo.union(extra)) }
key(kVK_ANSI_P,.maskCommand)
key(kVK_ANSI_P,.maskShift)
key(kVK_ANSI_P,combo,mapped:true)
key(kVK_ANSI_P,combo,repeating:true,mapped:true)
key(kVK_ANSI_P,.maskCommand,repeating:true,suppress:true)
key(kVK_ANSI_P,[],repeating:true,suppress:true)
key(kVK_ANSI_P,combo.union(.maskControl),repeating:true,suppress:true)
key(kVK_ANSI_P,[],down:false,mapped:true)
key(kVK_ANSI_P,combo,down:false)
key(kVK_ANSI_P,combo.union(.maskAlphaShift),mapped:true)
key(kVK_ANSI_P,combo,down:false,active:false,mapped:true)

key(kVK_ANSI_K, .maskCommand)
mappings.hyperK = true
key(kVK_ANSI_K, .maskCommand, repeating:true)
key(kVK_ANSI_K, .maskCommand, down:false)
key(kVK_ANSI_K, .maskCommand, active:false)
key(kVK_ANSI_J, .maskCommand)
for extra: CGEventFlags in [.maskShift, .maskControl, .maskAlternate, .maskSecondaryFn] {
    key(kVK_ANSI_K, [.maskCommand, extra])
}
key(kVK_ANSI_K, hyper)
key(kVK_ANSI_P, combo, mapped:true)
key(kVK_ANSI_K, .maskCommand, hyperK:true)
key(kVK_ANSI_K, .maskCommand, repeating:true, hyperK:true)
key(kVK_ANSI_P, combo, down:false, mapped:true)
key(kVK_ANSI_K, combo, repeating:true, suppress:true)
mappings.hyperK = false
key(kVK_ANSI_K, .maskCommand, repeating:true, suppress:true)
key(kVK_ANSI_K, [], down:false, hyperK:true)
key(kVK_ANSI_K, [], down:false)
mappings = Mappings(hyperK: true)
key(kVK_ANSI_P, combo)
key(kVK_ANSI_K, [.maskCommand, .maskAlphaShift], hyperK:true)
key(kVK_ANSI_K, .maskCommand, down:false, active:false, hyperK:true)

_ = NSApplication.shared
let overlay = Overlay()
expect(overlay.ignoresMouseEvents && !overlay.canBecomeKey && !overlay.canBecomeMain, "click through")
expect(overlay.collectionBehavior.contains(.fullScreenAuxiliary), "fullscreen")
let tab = CGRect(x:100,y:200,width:36,height:36)
overlay.show(Placement(tab:tab,rail:tab.insetBy(dx:-8,dy:-80)),style:Style())
expect(overlay.isVisible && overlay.frame.size == tab.size, "show panel")
overlay.show(nil,style:Style())
expect(!overlay.isVisible,"hide panel")

// Drive the controller with a stand-in for macOS and Safari.
final class FakeReader: TabReader {
    private let lock = NSLock()
    private var placement: Placement?
    private var pause = 0.0
    private var held = false
    let started = DispatchSemaphore(value: 0), release = DispatchSemaphore(value: 0), finished = DispatchSemaphore(value: 0)
    var result: Placement? {
        get { lock.withLock { placement } }
        set { lock.withLock { placement = newValue } }
    }
    var delay: Double {
        get { lock.withLock { pause } }
        set { lock.withLock { pause = newValue } }
    }
    func holdNext() { lock.withLock { held = true } }
    func sample() -> Placement? {
        let (value, wait, hold) = lock.withLock { defer { held = false }; return (placement, pause, held) }
        Thread.sleep(forTimeInterval: wait)
        if hold { started.signal(); release.wait(); finished.signal() }
        return value
    }
}
func wait(_ limit: TimeInterval = 3, until done: () -> Bool) -> Bool {
    let end = Date() + limit
    while Date() < end {
        if done() { return true }
        RunLoop.main.run(until: Date() + 0.01)
    }
    return done()
}
for key in ["highlight", "remap", "slackRemap", "safariHyperK", "slackHyperK", "style"] { UserDefaults.standard.removeObject(forKey: key) }
let placed = Placement(tab: tab, rail: tab.insetBy(dx: -8, dy: -80))
let fake = FakeReader()
fake.result = placed
var access = false
var front: pid_t? = nil
var logins = 0
var answers: [AXError] = []
var asked: [String] = []
final class FakeKeyboard: ShortcutTargeting {
    var paused = false
    var fails = false
    var target: pid_t?
    func resetPause() { paused = false }
    var mappings = Mappings()
    func setTarget(_ pid: pid_t?, mappings: Mappings) -> Bool {
        self.mappings = mappings
        target = pid
        return pid == nil || !fails
    }
}
let keyboard = FakeKeyboard()
var bundle = "com.apple.Safari"
UserDefaults.standard.set(true, forKey: "remap")
let controller = Controller(system: System(
    trusted: { access }, frontmost: { front.map { FrontApp(bundle: bundle, pid: $0) } },
    keyboard: keyboard, login: { logins += 1; return .notRegistered },
    reader: { _ in fake },
    subscribe: { _, _, name, _ in asked.append(name); return answers.isEmpty ? .success : answers.removeFirst() }))
expect(controller.remap && !controller.slackRemap && !controller.safariHyperK && !controller.slackHyperK, "upgrade keeps Safari only")
expect(controller.status == "Accessibility needed" && !controller.overlay.isVisible, "no access")
access = true
controller.reconcile()
expect(controller.status == "Waiting for Safari" && asked.isEmpty, "Safari in background")

answers = [.success, .cannotComplete, .notificationUnsupported]
front = getpid()
controller.reconcile()
expect(asked == Array(SampleState.notifications.prefix(2)), "stop asking an unresponsive Safari")
asked = []
controller.reconcile()
expect(asked == Array(SampleState.notifications.dropFirst(2)) + [SampleState.notifications[1]], "retry missing notifications")
asked = []
controller.reconcile()
expect(asked.isEmpty, "subscribe once and drop unsupported")
expect(wait { controller.overlay.isVisible } && controller.status == "Tracking selected tab", "track tab")

fake.result = nil
expect(wait { !controller.overlay.isVisible } && controller.status == "No visible vertical tab", "tab disappears")
fake.result = placed
expect(wait { controller.overlay.isVisible }, "tab returns")
fake.delay = 0.5
expect(wait { !controller.overlay.isVisible }, "hide while Safari is slow")
fake.delay = 0
expect(wait { controller.overlay.isVisible }, "recover from slow Safari")
front = nil
controller.reconcile()
expect(!controller.overlay.isVisible && controller.status == "Waiting for Safari", "hide when Safari loses focus")
front = getpid()
controller.reconcile()
expect(asked == SampleState.notifications && wait { controller.overlay.isVisible }, "resume with Safari")
fake.holdNext()
expect(wait { fake.started.wait(timeout: .now()) == .success }, "read in flight")
controller.enabled = false
expect(!controller.overlay.isVisible && controller.status == "Highlight off", "switch off")
fake.release.signal()
fake.finished.wait()
_ = wait(0.2) { controller.overlay.isVisible }
expect(!controller.overlay.isVisible, "ignore a read that finishes after switching off")
expect(logins == 1, "no login check while tracking")
NotificationCenter.default.post(name: NSWindow.didBecomeKeyNotification, object: nil)
expect(logins == 2, "check login when the panel opens")
expect(keyboard.target == getpid(), "Safari shortcut with highlighting off")
bundle = "com.tinyspeck.slackmacgap"
front = 42
controller.enabled = true
expect(keyboard.target == nil && controller.status == "Waiting for Safari", "Slack requires opt-in")
controller.slackRemap = true
expect(keyboard.target == 42 && !controller.overlay.isVisible, "Slack shortcut without overlay")
controller.enabled = false
controller.remap = false
expect(keyboard.target == 42, "independent Slack shortcut")
access = false
controller.reconcile()
expect(keyboard.target == nil, "detach on permission loss")
access = true
front = 43
controller.reconcile()
expect(keyboard.target == 43, "recover with new Slack PID")
keyboard.fails = true
controller.reconcile()
expect(controller.failedApps == ["Slack"], "Slack failure")
keyboard.fails = false
bundle = "com.apple.Safari"
front = getpid()
controller.reconcile()
expect(keyboard.target == nil, "Slack consent excludes Safari")
controller.remap = true
expect(keyboard.target == getpid() && controller.failedApps == ["Slack"], "Safari success preserves Slack warning")
controller.slackRemap = false
expect(controller.failedApps.isEmpty, "disable clears warning")
controller.slackRemap = true
keyboard.paused = true
controller.reconcile()
expect(controller.shortcutPaused && keyboard.target == nil, "pause detaches")
controller.remap = false
expect(keyboard.paused, "one switch cannot resume the other")
bundle = "com.tinyspeck.slackmacgap"
front = 43
controller.resumeShortcuts()
expect(!controller.shortcutPaused && keyboard.target == 43, "explicit resume")
for app in ["com.apple.Safari", "com.tinyspeck.slackmacgap"] {
    bundle = app
    let safari = app == "com.apple.Safari"
    front = safari ? getpid() : 43
    for palette in [false, true] {
        for hyperK in [false, true] {
            controller.remap = safari ? palette : !palette
            controller.slackRemap = safari ? !palette : palette
            controller.safariHyperK = safari ? hyperK : !hyperK
            controller.slackHyperK = safari ? !hyperK : hyperK
            expect(keyboard.target == (palette || hyperK ? front : nil), "target by enabled mappings")
            expect(keyboard.mappings == Mappings(palette: palette, hyperK: hyperK), "independent mappings")
            expect(UserDefaults.standard.bool(forKey: safari ? "safariHyperK" : "slackHyperK") == hyperK, "save Hyper K")
        }
    }
}
controller.slackRemap = false
keyboard.fails = true
controller.reconcile()
expect(controller.failedApps == ["Slack"], "Hyper K alone reports failure")
keyboard.fails = false
keyboard.paused = true
controller.reconcile()
expect(controller.shortcutPaused && keyboard.target == nil, "Hyper K alone respects pause")
controller.resumeShortcuts()
expect(keyboard.target == 43 && keyboard.mappings == Mappings(hyperK: true), "resume Hyper K alone")
bundle = "com.tinyspeck.slackmacgap.helper"
controller.reconcile()
expect(keyboard.target == nil, "exclude other processes")
for key in ["highlight", "remap", "slackRemap", "safariHyperK", "slackHyperK", "style"] { UserDefaults.standard.removeObject(forKey: key) }
print("\(checks) checks passed")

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
expect(style.mark == .both && !style.tint && style.rgb == 0xFF4FD8, "palette")
expect([style.width, style.strip, style.radius, style.padding] == [2,3,8,2], "geometry")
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
    expect(Reader.visibleFrame(row) { $0 >= face.maxY ? .sidebar : .tab } == face, "group end")
    expect(Reader.visibleFrame(row) { _ in .tab } == row, "full group header")
    expect(Reader.visibleFrame(face) { _ in .tab } == face, "ordinary tab")
    expect(Reader.visibleFrame(face) { $0 >= face.maxY - 2 ? .sidebar : .tab } == nil, "clipped normal row")
    expect(Reader.visibleFrame(row) { $0 >= face.maxY ? .other : .tab } == nil, "covered group end")
    expect(Reader.visibleFrame(row) { $0 >= face.maxY - 2 ? .sidebar : .tab } == nil, "hidden edge")
    for y in [row.minY + 2, row.midY, face.maxY - 2] {
        expect(Reader.visibleFrame(row) { $0 == y ? .other : ($0 >= face.maxY ? .sidebar : .tab) } == nil,
               "obscured group tab")
    }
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
func key(_ code: Int, _ flags: CGEventFlags, down: Bool = true, active: Bool = true,
         repeating: Bool = false, mapped: Bool = false, suppress: Bool = false) {
    let event = CGEvent(keyboardEventSource:nil,virtualKey:CGKeyCode(code),keyDown:down)!
    event.flags = flags
    var original: UniChar = 112
    event.keyboardSetUnicodeString(stringLength: 1, unicodeString: &original)
    event.setIntegerValueField(.keyboardEventAutorepeat, value:repeating ? 1 : 0)
    let pass = rule.apply(event, type:down ? .keyDown : .keyUp, active:active)
    expect(event.getIntegerValueField(.keyboardEventKeycode) == Int64(mapped ? kVK_ANSI_K : code), "key code")
    expect(pass != suppress, "repeat filtering")
    var actual: UniChar = 0
    var count = 0
    event.keyboardGetUnicodeString(maxStringLength: 1, actualStringLength: &count, unicodeString: &actual)
    expect(actual == (mapped ? (flags.contains(.maskAlphaShift) ? 75 : 107) : 112), "characters")
    expect(event.flags == (mapped ? flags.subtracting(.maskShift) : flags), "flags")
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

_ = NSApplication.shared
let overlay = Overlay()
expect(overlay.ignoresMouseEvents && !overlay.canBecomeKey && !overlay.canBecomeMain, "click through")
expect(overlay.collectionBehavior.contains(.fullScreenAuxiliary), "fullscreen")
let tab = CGRect(x:100,y:200,width:36,height:36)
overlay.show(Placement(tab:tab,rail:tab.insetBy(dx:-8,dy:-80)),style:Style())
expect(overlay.isVisible && overlay.frame.size == CGSize(width:40,height:40), "show panel")
overlay.show(nil,style:Style())
expect(!overlay.isVisible,"hide panel")
print("\(checks) checks passed")

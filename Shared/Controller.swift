import Cocoa
import Combine
import ServiceManagement

// A selection or focus change supersedes any in-flight Accessibility read.
enum SampleState {
    case idle, reading, moving, superseded

    static let notifications = ["AXFocusedWindowChanged", "AXWindowMoved", "AXWindowResized",
                                "AXSelectedChildrenChanged", "AXSelectedRowsChanged"]

    mutating func invalidate(motionOnly: Bool = false) {
        guard self == .reading || self == .moving else { return }
        self = motionOnly ? .moving : .superseded
    }

    mutating func finish(elapsed: TimeInterval) -> Bool {
        defer { self = .idle }
        // During a drag accept at most one frame of lag. Selection changes always win.
        return self == .reading || (self == .moving && elapsed < 0.04)
    }
}

// What the controller asks of macOS. Tests replace these.
struct System {
    var trusted: () -> Bool = { AXIsProcessTrusted() }
    var safari: () -> pid_t? = {
        guard let front = NSWorkspace.shared.frontmostApplication,
              front.bundleIdentifier == "com.apple.Safari" else { return nil }
        return front.processIdentifier
    }
    var login: () -> SMAppService.Status = { SMAppService.mainApp.status }
    var reader: (pid_t) -> TabReader = { Reader(pid: $0) }
    var subscribe: (AXObserver, AXUIElement, String, UnsafeMutableRawPointer) -> AXError = {
        AXObserverAddNotification($0, $1, $2 as CFString, $3)
    }
}

final class Controller: NSObject, ObservableObject {
    @Published var style = Style.load() { didSet { style.save() } }
    @Published var enabled = UserDefaults.standard.object(forKey: "highlight") as? Bool ?? true {
        didSet { UserDefaults.standard.set(enabled, forKey: "highlight"); reconcile() }
    }
    #if REMAPPER
    @Published var remap = UserDefaults.standard.bool(forKey: "remap") {
        didSet {
            if !remap { keyboard.resetPause() }
            UserDefaults.standard.set(remap, forKey: "remap")
            reconcile()
        }
    }
    private let keyboard = KeyRemapper()
    @Published private(set) var keyFailed = false
    #endif
    @Published private(set) var trusted: Bool
    @Published private(set) var status = "Waiting for Safari"
    @Published var loginError: String?
    @Published private(set) var login: SMAppService.Status
    private let system: System
    let overlay = Overlay()
    private let queue = DispatchQueue(label: "Safari tab geometry", qos: .userInitiated)
    private var reader: TabReader?
    private var timer: Timer?
    private var observing: AXObserver?
    private var unsubscribed: [String] = []
    private var lastPosition: Placement?
    private var motionUntil: TimeInterval = 0
    private var started: TimeInterval = 0
    private var sampleState = SampleState.idle
    private var pid: pid_t?

    init(system: System = System()) {
        self.system = system
        trusted = system.trusted()
        login = system.login()
        super.init()
        let center = NSWorkspace.shared.notificationCenter
        for name in [NSWorkspace.didActivateApplicationNotification,
                     NSWorkspace.activeSpaceDidChangeNotification, NSWorkspace.didWakeNotification] {
            center.addObserver(self, selector: #selector(workspaceChanged), name: name, object: nil)
        }
        // The login item only matters while the panel is open, and asking macOS blocks.
        NotificationCenter.default.addObserver(self, selector: #selector(refreshLogin),
                                               name: NSWindow.didBecomeKeyNotification, object: nil)
        let refresh = Timer(timeInterval: 2, repeats: true) { [weak self] _ in self?.reconcile() }
        RunLoop.main.add(refresh, forMode: .common)
        reconcile()
    }

    func setLogin(_ on: Bool) {
        do {
            if on { try SMAppService.mainApp.register() }
            else { try SMAppService.mainApp.unregister() }
            loginError = nil
        } catch { loginError = error.localizedDescription }
        refreshLogin()
    }

    @objc private func refreshLogin() {
        let current = system.login()
        if login != current { login = current }
    }

    @objc private func workspaceChanged() {
        let previous = reader
        reconcile()
        if let previous, previous === reader { geometryChanged() }
    }

    private func geometryChanged(motionOnly: Bool = false) {
        motionUntil = ProcessInfo.processInfo.systemUptime + 0.5
        sampleState.invalidate(motionOnly: motionOnly)
        if !motionOnly { overlay.show(nil, style: style) }
        sample()
    }

    func reconcile() {
        let access = system.trusted()
        if trusted != access { trusted = access }
        let target = access ? system.safari() : nil
        #if REMAPPER
        let failed = !keyboard.setTarget(remap ? target : nil)
        if failed, target != nil { keyFailed = true }
        else if !remap || target != nil { if keyFailed { keyFailed = false } }
        #endif
        if pid != target || !enabled {
            if let observing {
                CFRunLoopRemoveSource(CFRunLoopGetMain(), AXObserverGetRunLoopSource(observing), .commonModes)
                self.observing = nil
            }
            lastPosition = nil
            overlay.show(nil, style: style)
        }
        guard enabled, let target else {
            timer?.invalidate()
            timer = nil
            reader = nil
            pid = nil
            report(!access ? "Accessibility needed" : enabled ? "Waiting for Safari" : "Highlight off")
            return
        }
        guard pid != target else { subscribe(to: target); return }
        timer?.invalidate()
        pid = target
        reader = system.reader(target)
        unsubscribed = SampleState.notifications
        subscribe(to: target)
        sample()
    }

    // Safari can refuse while it launches. Each reconcile retries what is still missing.
    private func subscribe(to target: pid_t) {
        guard !unsubscribed.isEmpty else { return }
        if observing == nil {
            var observer: AXObserver?
            guard AXObserverCreate(target, { _, _, notification, ref in
                guard let ref else { return }
                let motion = ["AXWindowMoved", "AXWindowResized"].contains(notification as String)
                Unmanaged<Controller>.fromOpaque(ref).takeUnretainedValue().geometryChanged(motionOnly: motion)
            }, &observer) == .success, let observer else { return }
            observing = observer
            CFRunLoopAddSource(CFRunLoopGetMain(), AXObserverGetRunLoopSource(observer), .commonModes)
        }
        guard let observing else { return }
        let app = AXUIElementCreateApplication(target)
        for name in unsubscribed {
            let result = system.subscribe(observing, app, name, Unmanaged.passUnretained(self).toOpaque())
            if [.success, .notificationAlreadyRegistered, .notificationUnsupported].contains(result) {
                unsubscribed.removeAll { $0 == name }
            } else if result == .cannotComplete {
                // Safari is not answering. Stop blocking, and start with the others next time.
                unsubscribed.removeAll { $0 == name }
                unsubscribed.append(name)
                return
            }
        }
    }

    // Safari does not consistently notify on scroll. Sample faster only during motion.
    private func schedule(after delay: TimeInterval) {
        timer?.invalidate()
        let tick = Timer(timeInterval: delay, repeats: false) { [weak self] _ in self?.sample() }
        RunLoop.main.add(tick, forMode: .common)
        timer = tick
    }

    private func report(_ value: String) {
        if status != value { status = value }
    }

    private func sample() {
        guard let reader else { return }
        let now = ProcessInfo.processInfo.systemUptime
        if sampleState != .idle {
            if now - started >= 0.35 { overlay.show(nil, style: style) }
            schedule(after: 0.15)
            return
        }
        started = now
        schedule(after: 0.36)
        sampleState = .reading
        queue.async {
            let result = reader.sample()
            DispatchQueue.main.async {
                let finish = ProcessInfo.processInfo.systemUptime
                let current = self.sampleState.finish(elapsed: finish - now)
                guard self.reader === reader else { self.sample(); return }
                guard self.system.safari() == self.pid else { self.reconcile(); return }
                guard current else {
                    self.overlay.show(nil, style: self.style)
                    self.sample()
                    return
                }
                guard finish - now < 0.35 else {
                    self.overlay.show(nil, style: self.style)
                    self.schedule(after: 0.2)
                    return
                }
                if self.lastPosition != result { self.motionUntil = finish + 0.5 }
                self.lastPosition = result
                self.schedule(after: finish < self.motionUntil ? 0.04 : 0.2)
                self.overlay.show(result, style: self.style)
                self.report(result == nil ? "No visible vertical tab" : "Tracking selected tab")
            }
        }
    }
}

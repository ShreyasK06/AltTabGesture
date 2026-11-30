import AppKit
import ServiceManagement
import AltTabGestureCore

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private static let enabledKey = "enabled"
    private static let promptedKey = "didPromptAccessibility"
    private static let tapCloseWindowKey = "tapCloseWindow"
    private static let transientStatusDuration: TimeInterval = 4

    private static let config = GestureConfig.fromDefaults { UserDefaults.standard.object(forKey: $0) }
    private let recognizer = GestureRecognizer(config: AppDelegate.config)
    /// Wall-clock expiry for a finger-count dip, in case frames stop arriving during it.
    private var dipExpiry: DispatchWorkItem?
    private let recorder = DiagnosticRecorder()
    private lazy var poster = RecordingKeyPoster(
        inner: PermissionGatedKeyPoster(
            inner: CGEventKeyPoster(),
            isTrusted: { CGEventKeyPoster.hasAccessibilityPermission(prompt: false) }),
        recorder: recorder,
        clock: { ProcessInfo.processInfo.systemUptime })
    private lazy var driver = ShortcutDriver(poster: poster, config: AppDelegate.config)
    private let source = MultitouchTouchSource()
    private let gate = ScrollSuppressionGate()
    private lazy var suppressor = ScrollSuppressor(gate: gate)

    private var statusItem: NSStatusItem!
    private let statusLine = NSMenuItem(title: "", action: nil, keyEquivalent: "")
    private let enableItem = NSMenuItem(title: "Enabled", action: #selector(toggleEnabled), keyEquivalent: "")
    private let loginItem = NSMenuItem(title: "Launch at Login", action: #selector(toggleLogin), keyEquivalent: "")
    private let tapItem = NSMenuItem(title: "Three-finger tap closes window (⌘W)", action: #selector(toggleTapCloseWindow), keyEquivalent: "")
    private var timeoutTimer: Timer?
    private var permissionTimer: Timer?
    private var signalSources: [DispatchSourceSignal] = []
    private let grantItem = NSMenuItem(title: "Grant Accessibility Permission…", action: #selector(openAccessibilitySettings), keyEquivalent: "")

    private var enabled = true
    private var trusted = false
    private var sourceRunning = false
    private var lastFrameTime: TimeInterval?
    private var knownDeviceCount: Int?
    private var sourceError: String?
    private var loginError: String?
    private var tapCloseWindowEnabled = true
    private var transientStatus: String?
    private var transientStatusExpiry: TimeInterval = 0

    func applicationDidFinishLaunching(_ notification: Notification) {
        UserDefaults.standard.register(defaults: [Self.enabledKey: true, Self.tapCloseWindowKey: true])
        enabled = UserDefaults.standard.bool(forKey: Self.enabledKey)
        tapCloseWindowEnabled = UserDefaults.standard.bool(forKey: Self.tapCloseWindowKey)

        source.onFrame = { [weak self] frame in
            MainActor.assumeIsolated { self?.handleFrame(frame) }
        }

        buildMenu()

        // Prompt only on the very first launch; afterwards only silent checks.
        let defaults = UserDefaults.standard
        let firstLaunch = !defaults.bool(forKey: Self.promptedKey)
        if firstLaunch { defaults.set(true, forKey: Self.promptedKey) }
        trusted = CGEventKeyPoster.hasAccessibilityPermission(prompt: firstLaunch)

        // .common mode so the timers keep firing while the status menu is open.
        let timeout = Timer(timeInterval: 1, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.timeoutTick() }
        }
        let poll = Timer(timeInterval: 3, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.periodicCheck() }
        }
        RunLoop.main.add(timeout, forMode: .common)
        RunLoop.main.add(poll, forMode: .common)
        timeoutTimer = timeout
        permissionTimer = poll

        installSignalHandlers()

        NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.willSleepNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.releaseEverything(reason: "sleep") }
        }
        NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didWakeNotification, object: nil, queue: .main) { [weak self] _ in
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { [weak self] in
                MainActor.assumeIsolated { self?.restartSource() }
            }
        }

        apply()
    }

    func applicationDidBecomeActive(_ notification: Notification) {
        recheckPermission()
    }

    func applicationWillTerminate(_ notification: Notification) {
        releaseEverything(reason: "terminate")
        source.stop()
        releaseEverything(reason: "terminate")
        suppressor.stop()
    }

    // MARK: - Core wiring

    private func handleFrame(_ frame: TouchFrame) {
        guard enabled, trusted else { return }
        let now = ProcessInfo.processInfo.systemUptime
        lastFrameTime = now
        gate.noteTouchCount(frame.points.count, now: now)
        driver.noteFrame(now: now)
        let n = frame.points.count
        let sumX = frame.points.reduce(Float(0)) { $0 + $1.x }
        let sumY = frame.points.reduce(Float(0)) { $0 + $1.y }
        recorder.recordFrame(now: now, count: n, meanX: n > 0 ? sumX / Float(n) : 0,
                             meanY: n > 0 ? sumY / Float(n) : 0, deviceTimestamp: frame.timestamp)
        let jumpsBefore = recognizer.jumpGuardCount
        let events = recognizer.process(frame)
        if recognizer.jumpGuardCount != jumpsBefore {
            recorder.recordAction("jump guard re-anchor", now: now)
        }
        for event in events {
            recorder.recordEvent(event, now: now)
            driver.handle(event, now: now)
            if event == .tap { handleTap(now: now) }
        }
        updateDipExpiry()
    }

    /// Keeps exactly one pending expiry while the recognizer is in a dip, and none otherwise.
    private func updateDipExpiry() {
        guard recognizer.isInDip else { cancelDipExpiry(); return }
        guard dipExpiry == nil else { return }
        let item = DispatchWorkItem { [weak self] in
            MainActor.assumeIsolated { self?.fireDipExpiry() }
        }
        dipExpiry = item
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.config.dipGraceTime + 0.03, execute: item)
    }

    private func fireDipExpiry() {
        dipExpiry = nil
        guard recognizer.isInDip else { return }
        let now = ProcessInfo.processInfo.systemUptime
        recorder.recordAction("dip expiry fired", now: now)
        for event in recognizer.expireDip() {
            recorder.recordEvent(event, now: now)
            driver.handle(event, now: now)
        }
    }

    private func cancelDipExpiry() {
        dipExpiry?.cancel()
        dipExpiry = nil
    }

    /// A quick three-finger tap closes the front window with Command+W.
    private func handleTap(now: TimeInterval) {
        guard tapCloseWindowEnabled else { return }
        poster.tapCloseWindow()
        transientStatus = "Sent ⌘W"
        transientStatusExpiry = now + Self.transientStatusDuration
        updateMenu()
    }

    /// 1s tick: run the driver watchdogs, and drop scroll suppression if touch frames
    /// stopped arriving (the gate would otherwise stay stuck on its last 3+ count).
    private func timeoutTick() {
        let now = ProcessInfo.processInfo.systemUptime
        if driver.checkTimeout(now: now) {
            recorder.recordAction("release: timeout", now: now)
        }
        if transientStatus != nil, now >= transientStatusExpiry {
            transientStatus = nil
            updateMenu()
        }
        if let last = lastFrameTime, now - last > 1 { gate.reset(); suppressor.reset() }
    }

    /// Release everything, stop the touch source and let apply() start it again
    /// (after wake or a device-list change).
    private func restartSource() {
        recorder.recordAction("source restart", now: ProcessInfo.processInfo.systemUptime)
        releaseEverything(reason: "restart")
        if sourceRunning { source.stop(); sourceRunning = false }
        releaseEverything(reason: "restart")
        recognizer.clearHistory()
        sourceError = nil
        knownDeviceCount = nil
        apply()
    }

    /// Reset recognizer (feeding .ended to driver) and force the modifier up.
    private func releaseEverything(reason: String = "unspecified") {
        let now = ProcessInfo.processInfo.systemUptime
        recorder.recordAction("release: \(reason)", now: now)
        transientStatus = nil
        cancelDipExpiry()
        for event in recognizer.reset() {
            recorder.recordEvent(event, now: now)
            driver.handle(event, now: now)
        }
        driver.forceRelease()
        gate.reset()
        suppressor.stop()   // also clears the swallow tracker
    }

    /// Release the modifier and exit cleanly on SIGTERM/SIGINT.
    private func installSignalHandlers() {
        for sig in [SIGTERM, SIGINT] {
            signal(sig, SIG_IGN)
            let src = DispatchSource.makeSignalSource(signal: sig, queue: .main)
            src.setEventHandler { [weak self] in
                MainActor.assumeIsolated {
                    self?.releaseEverything(reason: "signal")
                    NSApp.terminate(nil)
                }
            }
            src.resume()
            signalSources.append(src)
        }
    }

    /// 3s tick: re-check permission, and retry a touch source that failed to start
    /// (e.g. no trackpad at launch).
    private func periodicCheck() {
        recheckPermission()
        if enabled && trusted && !sourceRunning && sourceError != nil {
            sourceError = nil
            apply()
        }
        if enabled && trusted && sourceError == nil && !suppressor.isRunning { _ = suppressor.start() }
        if sourceRunning, let count = source.deviceCount() {
            if let known = knownDeviceCount, known != count {
                restartSource()
            } else {
                knownDeviceCount = count
            }
        }
    }

    private func recheckPermission() {
        let now = CGEventKeyPoster.hasAccessibilityPermission(prompt: false)
        if now != trusted {
            recorder.recordAction(now ? "permission: granted" : "permission: lost",
                                  now: ProcessInfo.processInfo.systemUptime)
            trusted = now
            apply()
        }
    }

    /// Reconciles touch source and menu with enabled/trusted state.
    private func apply() {
        let shouldRun = enabled && trusted
        if !shouldRun {
            let reason = enabled ? "permission lost" : "disable"
            releaseEverything(reason: reason)
            if sourceRunning { source.stop(); sourceRunning = false }
            releaseEverything(reason: reason)
            sourceError = nil
        }
        if shouldRun && !sourceRunning && sourceError == nil {
            do {
                try source.start()
                sourceRunning = true
            } catch {
                releaseEverything(reason: "source start failed")
                sourceError = Self.describe(error)
            }
        }
        // Skipped while the touch source is failing, so the tap is not rebuilt every 3 s without a trackpad.
        if shouldRun && sourceError == nil && !suppressor.isRunning {
            _ = suppressor.start()   // failure is silent; retried on the 3s tick
        }
        // Poll quickly only while waiting for permission is already covered by the 3s timer.
        updateMenu()
    }

    private static func describe(_ error: Error) -> String {
        switch error as? TouchSourceError {
        case .noDevices: return "Trackpad access failed: no devices"
        case .frameworkUnavailable: return "Trackpad access failed: framework unavailable"
        case .symbolMissing(let name): return "Trackpad access failed: missing \(name)"
        case nil: return "Trackpad access failed: \(error.localizedDescription)"
        }
    }

    // MARK: - Menu

    private func buildMenu() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        if let button = statusItem.button {
            let image = NSImage(systemSymbolName: "hand.draw", accessibilityDescription: "AltTabGesture")
            image?.isTemplate = true
            button.image = image
        }
        enableItem.target = self
        tapItem.target = self
        loginItem.target = self
        let settings = NSMenuItem(title: "Open Trackpad Settings", action: #selector(openTrackpadSettings), keyEquivalent: "")
        settings.target = self
        grantItem.target = self
        let reminder = NSMenuItem(title: "Turn off macOS three-finger swipe gestures", action: nil, keyEquivalent: "")
        let saveLog = NSMenuItem(title: "Save Diagnostic Log…", action: #selector(saveDiagnosticLog), keyEquivalent: "")
        saveLog.target = self
        let quit = NSMenuItem(title: "Quit", action: #selector(quitApp), keyEquivalent: "q")
        quit.target = self

        let menu = NSMenu()
        menu.addItem(statusLine)
        menu.addItem(grantItem)
        menu.addItem(.separator())
        menu.addItem(enableItem)
        menu.addItem(tapItem)
        menu.addItem(loginItem)
        menu.addItem(.separator())
        menu.addItem(settings)
        menu.addItem(reminder)
        menu.addItem(.separator())
        menu.addItem(saveLog)
        menu.addItem(quit)
        statusItem.menu = menu
    }

    private func updateMenu() {
        if let loginError { statusLine.title = loginError }
        else if !enabled { statusLine.title = "Disabled" }
        else if !trusted { statusLine.title = "Needs Accessibility permission" }
        else if let sourceError { statusLine.title = sourceError }
        else if let transientStatus { statusLine.title = transientStatus }
        else { statusLine.title = "Active" }
        grantItem.isHidden = trusted
        enableItem.state = enabled ? .on : .off
        tapItem.state = tapCloseWindowEnabled ? .on : .off
        loginItem.state = SMAppService.mainApp.status == .enabled ? .on : .off
    }

    @objc private func toggleEnabled() {
        enabled.toggle()
        UserDefaults.standard.set(enabled, forKey: Self.enabledKey)
        sourceError = nil
        apply()
    }

    @objc private func toggleTapCloseWindow() {
        tapCloseWindowEnabled.toggle()
        UserDefaults.standard.set(tapCloseWindowEnabled, forKey: Self.tapCloseWindowKey)
        updateMenu()
    }

    @objc private func toggleLogin() {
        do {
            if SMAppService.mainApp.status == .enabled {
                try SMAppService.mainApp.unregister()
            } else {
                try SMAppService.mainApp.register()
            }
            loginError = nil
        } catch {
            loginError = "Launch at Login failed: \(error.localizedDescription)"
        }
        updateMenu()
    }

    @objc private func openTrackpadSettings() {
        let urls = ["x-apple.systempreferences:com.apple.Trackpad-Settings.extension",
                    "x-apple.systempreferences:com.apple.preference.trackpad"]
        for s in urls {
            if let url = URL(string: s), NSWorkspace.shared.open(url) { return }
        }
        NSWorkspace.shared.open(URL(fileURLWithPath: "/System/Applications/System Settings.app"))
    }

    @objc private func openAccessibilitySettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
            NSWorkspace.shared.open(url)
        }
    }

    @objc private func saveDiagnosticLog() {
        let now = ProcessInfo.processInfo.systemUptime
        recorder.recordAction("save requested", now: now)
        let stamp = DateFormatter()
        stamp.locale = Locale(identifier: "en_US_POSIX")
        stamp.dateFormat = "yyyyMMdd-HHmmss"
        let fm = FileManager.default
        let dir = fm.homeDirectoryForCurrentUser.appendingPathComponent("Library/Logs/AltTabGesture", isDirectory: true)
        let file = dir.appendingPathComponent("touch-log-\(stamp.string(from: Date())).txt")
        do {
            try fm.createDirectory(at: dir, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
            let text = recorder.snapshot(header: diagnosticHeader())
            guard fm.createFile(atPath: file.path, contents: Data(text.utf8), attributes: [.posixPermissions: 0o600]) else {
                throw CocoaError(.fileWriteUnknown)
            }
            NSWorkspace.shared.activateFileViewerSelecting([file])
            transientStatus = "Saved log: \(file.lastPathComponent)"
        } catch {
            transientStatus = "Log save failed: \(error.localizedDescription)"
        }
        transientStatusExpiry = now + Self.transientStatusDuration
        updateMenu()
    }

    private func diagnosticHeader() -> String {
        let c = Self.config
        let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "unknown"
        return """
        AltTabGesture diagnostic log
        Saved: \(ISO8601DateFormatter().string(from: Date()))
        App version: \(version)
        macOS: \(ProcessInfo.processInfo.operatingSystemVersionString)
        Enabled: \(enabled)  Trusted: \(trusted)  Tap closes window: \(tapCloseWindowEnabled)
        Config: stepThreshold=\(c.stepThreshold) settleFrames=\(c.settleFrames) verticalRatio=\(c.verticalRatio) \
        invertDirection=\(c.invertDirection) inactivityTimeout=\(c.inactivityTimeout) \
        frameSilenceTimeout=\(c.frameSilenceTimeout) verticalStepThreshold=\(c.verticalStepThreshold) \
        invertVertical=\(c.invertVertical) tapMaxDuration=\(c.tapMaxDuration) tapMaxTravel=\(c.tapMaxTravel) \
        tapIgnoreAfterSession=\(c.tapIgnoreAfterSession) tapEpisodeMax=\(c.tapEpisodeMax) \
        dipGraceTime=\(c.dipGraceTime) reversalFactor=\(c.reversalFactor) maxStepsPerFrame=\(c.maxStepsPerFrame)
        Contents: finger counts and mean positions, gesture decisions and key posts attempted by this app (before the permission check) only.
        """
    }

    @objc private func quitApp() {
        NSApp.terminate(nil)
    }
}

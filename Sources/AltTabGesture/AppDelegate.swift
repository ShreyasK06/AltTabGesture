import AppKit
import ServiceManagement
import AltTabGestureCore

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private static let enabledKey = "enabled"
    private static let promptedKey = "didPromptAccessibility"
    private static let tapForceQuitKey = "tapForceQuit"
    private static let transientStatusDuration: TimeInterval = 4

    private static let config = GestureConfig.fromDefaults { UserDefaults.standard.object(forKey: $0) }
    private let recognizer = GestureRecognizer(config: AppDelegate.config)
    private let driver = ShortcutDriver(poster: PermissionGatedKeyPoster(
        inner: CGEventKeyPoster(),
        isTrusted: { CGEventKeyPoster.hasAccessibilityPermission(prompt: false) }),
        config: AppDelegate.config)
    private let source = MultitouchTouchSource()
    private let gate = ScrollSuppressionGate()
    private lazy var suppressor = ScrollSuppressor(gate: gate)

    private var statusItem: NSStatusItem!
    private let statusLine = NSMenuItem(title: "", action: nil, keyEquivalent: "")
    private let enableItem = NSMenuItem(title: "Enabled", action: #selector(toggleEnabled), keyEquivalent: "")
    private let loginItem = NSMenuItem(title: "Launch at Login", action: #selector(toggleLogin), keyEquivalent: "")
    private let tapItem = NSMenuItem(title: "Three-finger tap force quits frontmost app", action: #selector(toggleTapForceQuit), keyEquivalent: "")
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
    private var tapForceQuitEnabled = true
    private var forceQuitPolicy = ForceQuitPolicy()
    private var transientStatus: String?
    private var transientStatusExpiry: TimeInterval = 0

    func applicationDidFinishLaunching(_ notification: Notification) {
        UserDefaults.standard.register(defaults: [Self.enabledKey: true, Self.tapForceQuitKey: true])
        enabled = UserDefaults.standard.bool(forKey: Self.enabledKey)
        tapForceQuitEnabled = UserDefaults.standard.bool(forKey: Self.tapForceQuitKey)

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
            MainActor.assumeIsolated { self?.releaseEverything() }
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
        releaseEverything()
        source.stop()
        releaseEverything()
        suppressor.stop()
    }

    // MARK: - Core wiring

    private func handleFrame(_ frame: TouchFrame) {
        guard enabled, trusted else { return }
        let now = ProcessInfo.processInfo.systemUptime
        lastFrameTime = now
        gate.noteTouchCount(frame.points.count, now: now)
        driver.noteFrame(now: now)
        for event in recognizer.process(frame) {
            driver.handle(event, now: now)
            if event == .tap { handleTap(now: now) }
        }
    }

    /// A quick three-finger tap: force quit the frontmost app unless the policy protects it.
    private func handleTap(now: TimeInterval) {
        guard tapForceQuitEnabled,
              let app = NSWorkspace.shared.frontmostApplication,
              app.processIdentifier != ProcessInfo.processInfo.processIdentifier,
              forceQuitPolicy.shouldForceQuit(bundleID: app.bundleIdentifier, now: now)
        else { return }
        let name = app.localizedName ?? app.bundleIdentifier ?? "app"
        app.forceTerminate()
        transientStatus = "Force quit \(name)"
        transientStatusExpiry = now + Self.transientStatusDuration
        updateMenu()
    }

    /// 1s tick: run the driver watchdogs, and drop scroll suppression if touch frames
    /// stopped arriving (the gate would otherwise stay stuck on its last 3+ count).
    private func timeoutTick() {
        let now = ProcessInfo.processInfo.systemUptime
        driver.checkTimeout(now: now)
        if transientStatus != nil, now >= transientStatusExpiry {
            transientStatus = nil
            updateMenu()
        }
        if let last = lastFrameTime, now - last > 1 { gate.reset(); suppressor.reset() }
    }

    /// Release everything, stop the touch source and let apply() start it again
    /// (after wake or a device-list change).
    private func restartSource() {
        releaseEverything()
        if sourceRunning { source.stop(); sourceRunning = false }
        releaseEverything()
        sourceError = nil
        knownDeviceCount = nil
        apply()
    }

    /// Reset recognizer (feeding .ended to driver) and force the modifier up.
    private func releaseEverything() {
        let now = ProcessInfo.processInfo.systemUptime
        transientStatus = nil
        for event in recognizer.reset() { driver.handle(event, now: now) }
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
                    self?.releaseEverything()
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
            trusted = now
            apply()
        }
    }

    /// Reconciles touch source and menu with enabled/trusted state.
    private func apply() {
        let shouldRun = enabled && trusted
        if !shouldRun {
            releaseEverything()
            if sourceRunning { source.stop(); sourceRunning = false }
            releaseEverything()
            sourceError = nil
        }
        if shouldRun && !sourceRunning && sourceError == nil {
            do {
                try source.start()
                sourceRunning = true
            } catch {
                releaseEverything()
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
        tapItem.state = tapForceQuitEnabled ? .on : .off
        loginItem.state = SMAppService.mainApp.status == .enabled ? .on : .off
    }

    @objc private func toggleEnabled() {
        enabled.toggle()
        UserDefaults.standard.set(enabled, forKey: Self.enabledKey)
        sourceError = nil
        apply()
    }

    @objc private func toggleTapForceQuit() {
        tapForceQuitEnabled.toggle()
        UserDefaults.standard.set(tapForceQuitEnabled, forKey: Self.tapForceQuitKey)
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

    @objc private func quitApp() {
        NSApp.terminate(nil)
    }
}

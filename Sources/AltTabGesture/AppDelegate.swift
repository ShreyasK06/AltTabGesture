import AppKit
import ServiceManagement
import AltTabGestureCore

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private static let enabledKey = "enabled"

    private let recognizer = GestureRecognizer()
    private let driver = ShortcutDriver(poster: PermissionGatedKeyPoster(
        inner: CGEventKeyPoster(),
        isTrusted: { CGEventKeyPoster.hasAccessibilityPermission(prompt: false) }))
    private let source = MultitouchTouchSource()

    private var statusItem: NSStatusItem!
    private let statusLine = NSMenuItem(title: "", action: nil, keyEquivalent: "")
    private let enableItem = NSMenuItem(title: "Enabled", action: #selector(toggleEnabled), keyEquivalent: "")
    private let loginItem = NSMenuItem(title: "Launch at Login", action: #selector(toggleLogin), keyEquivalent: "")
    private var timeoutTimer: Timer?
    private var permissionTimer: Timer?

    private var enabled = true
    private var trusted = false
    private var sourceRunning = false
    private var sourceError: String?
    private var loginError: String?

    func applicationDidFinishLaunching(_ notification: Notification) {
        UserDefaults.standard.register(defaults: [Self.enabledKey: true])
        enabled = UserDefaults.standard.bool(forKey: Self.enabledKey)

        source.onFrame = { [weak self] frame in
            MainActor.assumeIsolated { self?.handleFrame(frame) }
        }

        buildMenu()

        // Prompt once on first launch; afterwards only silent checks.
        trusted = CGEventKeyPoster.hasAccessibilityPermission(prompt: true)

        timeoutTimer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.driver.checkTimeout(now: ProcessInfo.processInfo.systemUptime) }
        }
        permissionTimer = Timer.scheduledTimer(withTimeInterval: 3, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.recheckPermission() }
        }

        NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.willSleepNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.releaseEverything() }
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
    }

    // MARK: - Core wiring

    private func handleFrame(_ frame: TouchFrame) {
        guard enabled, trusted else { return }
        let now = ProcessInfo.processInfo.systemUptime
        for event in recognizer.process(frame) { driver.handle(event, now: now) }
    }

    /// Reset recognizer (feeding .ended to driver) and force the modifier up.
    private func releaseEverything() {
        let now = ProcessInfo.processInfo.systemUptime
        for event in recognizer.reset() { driver.handle(event, now: now) }
        driver.forceRelease()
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
        } else if !sourceRunning && sourceError == nil {
            do {
                try source.start()
                sourceRunning = true
            } catch {
                releaseEverything()
                sourceError = Self.describe(error)
            }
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
        loginItem.target = self
        let settings = NSMenuItem(title: "Open Trackpad Settings", action: #selector(openTrackpadSettings), keyEquivalent: "")
        settings.target = self
        let reminder = NSMenuItem(title: "Turn off macOS three-finger swipe gestures", action: nil, keyEquivalent: "")
        let quit = NSMenuItem(title: "Quit", action: #selector(quitApp), keyEquivalent: "q")
        quit.target = self

        let menu = NSMenu()
        menu.addItem(statusLine)
        menu.addItem(.separator())
        menu.addItem(enableItem)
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
        else { statusLine.title = "Active" }
        enableItem.state = enabled ? .on : .off
        loginItem.state = SMAppService.mainApp.status == .enabled ? .on : .off
    }

    @objc private func toggleEnabled() {
        enabled.toggle()
        UserDefaults.standard.set(enabled, forKey: Self.enabledKey)
        sourceError = nil
        apply()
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

    @objc private func quitApp() {
        NSApp.terminate(nil)
    }
}

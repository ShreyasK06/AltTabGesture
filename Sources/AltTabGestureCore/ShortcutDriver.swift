import Foundation

/// Translates gesture events into a held Option modifier plus Tab taps.
/// `.began` only arms; Option is pressed right before the first Tab so a plain
/// three-finger tap or click never becomes an Option-click.
/// Pure logic: all key posting goes through `KeyPoster`.
public final class ShortcutDriver {
    private let poster: KeyPoster
    private let config: GestureConfig
    private var armed = false
    private var pressed = false
    private var lastActivity: TimeInterval = 0
    private var lastFrame: TimeInterval = 0

    public init(poster: KeyPoster, config: GestureConfig = .init()) {
        self.poster = poster
        self.config = config
    }

    public func handle(_ event: GestureEvent, now: TimeInterval) {
        switch event {
        case .began:
            armed = true
            lastActivity = now
            lastFrame = now
        case .step(.up), .step(.down):
            // Arrows only act inside an open switcher (Option already held).
            guard pressed else { return }
            lastActivity = now
            poster.tapArrow(up: event == .step(.up))
        case .step(let direction):
            guard armed || pressed else { return }
            if !pressed {
                pressed = true
                poster.setModifier(down: true)
            }
            lastActivity = now
            poster.tapTab(shift: direction == .previous)
        case .ended:
            release()
        case .tap:
            return
        }
    }

    /// Record that a touch frame arrived (call on every frame).
    public func noteFrame(now: TimeInterval) {
        lastFrame = now
    }

    /// Releases on inactivity or frame silence. Returns true when Option was actually released.
    @discardableResult
    public func checkTimeout(now: TimeInterval) -> Bool {
        guard armed || pressed else { return false }
        if now - lastActivity > config.inactivityTimeout
            || now - lastFrame > config.frameSilenceTimeout {
            let wasPressed = pressed
            release()
            return wasPressed
        }
        return false
    }

    public func forceRelease() {
        release()
    }

    private func release() {
        armed = false
        guard pressed else { return }
        pressed = false
        poster.setModifier(down: false)
    }
}

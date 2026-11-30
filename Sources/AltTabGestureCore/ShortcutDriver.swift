import Foundation

/// Translates gesture events into a held Option modifier plus Tab taps.
/// Pure logic: all key posting goes through `KeyPoster`.
public final class ShortcutDriver {
    private let poster: KeyPoster
    private let config: GestureConfig
    private var held = false
    private var lastActivity: TimeInterval = 0

    public init(poster: KeyPoster, config: GestureConfig = .init()) {
        self.poster = poster
        self.config = config
    }

    public func handle(_ event: GestureEvent, now: TimeInterval) {
        switch event {
        case .began:
            if !held {
                held = true
                poster.setModifier(down: true)
            }
            lastActivity = now
        case .step(let direction):
            guard held else { return }
            lastActivity = now
            poster.tapTab(shift: direction == .previous)
        case .ended:
            release()
        }
    }

    public func checkTimeout(now: TimeInterval) {
        if held && now - lastActivity > config.inactivityTimeout {
            release()
        }
    }

    public func forceRelease() {
        release()
    }

    private func release() {
        guard held else { return }
        held = false
        poster.setModifier(down: false)
    }
}

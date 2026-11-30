import Foundation

/// Decides whether scroll/swipe events should be swallowed: while three or more
/// fingers are down, and briefly after, so trailing inertia events are dropped too.
/// Touch frames and the event tap may run on different threads, hence the lock.
public final class ScrollSuppressionGate: @unchecked Sendable {
    private let holdAfter: TimeInterval
    private let lock = NSLock()
    private var count = 0
    private var lastThreePlus: TimeInterval?

    public init(holdAfter: TimeInterval = 0.5) {
        self.holdAfter = holdAfter
    }

    public func noteTouchCount(_ count: Int, now: TimeInterval) {
        lock.lock()
        defer { lock.unlock() }
        self.count = count
        if count >= 3 { lastThreePlus = now }
    }

    public func shouldSuppress(now: TimeInterval) -> Bool {
        lock.lock()
        defer { lock.unlock() }
        if count >= 3 { return true }
        guard let last = lastThreePlus else { return false }
        return now - last < holdAfter
    }

    public func reset() {
        lock.lock()
        defer { lock.unlock() }
        count = 0
        lastThreePlus = nil
    }
}

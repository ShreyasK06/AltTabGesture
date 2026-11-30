import Foundation

/// Extends scroll suppression across a whole scroll/momentum sequence.
///
/// The gate alone only covers the time fingers are down plus a short hold, but momentum
/// scrolling outlasts that, and a scroll that started before the third finger landed would be
/// left half-delivered. Once the gate has swallowed an event, this keeps swallowing the
/// continuation of that sequence until momentum ends, a new scroll begins, or `maxTail`
/// seconds pass since the gate was last active (a fail-open ceiling).
///
/// Phase values are the raw `NSEventPhase` bits: began 0x1, stationary 0x2, changed 0x4,
/// ended 0x8, cancelled 0x10, mayBegin 0x20; 0 means none.
/// The event tap callback and the main thread may both touch it, hence the lock.
public final class ScrollSwallowTracker: @unchecked Sendable {
    private static let endedOrCancelled = 0x8 | 0x10
    private static let beginning = 0x1 | 0x20
    private static let continuing = 0x2 | 0x4

    private let maxTail: TimeInterval
    private let lock = NSLock()
    private var swallowing = false
    private var lastActive: TimeInterval = 0

    public init(maxTail: TimeInterval = 3.0) {
        self.maxTail = maxTail
    }

    public func shouldSwallow(gateActive: Bool, scrollPhase: Int, momentumPhase: Int, now: TimeInterval) -> Bool {
        lock.lock()
        defer { lock.unlock() }
        if gateActive {
            swallowing = true
            lastActive = now
            return true
        }
        guard swallowing else { return false }
        if now - lastActive >= maxTail {
            swallowing = false
            return false
        }
        if scrollPhase & Self.beginning != 0 {
            swallowing = false
            return false
        }
        if momentumPhase & Self.endedOrCancelled != 0 {
            swallowing = false
            return false
        }
        if scrollPhase & Self.endedOrCancelled != 0 {
            // Finishes the scroll part; momentum may still follow, so keep swallowing.
            return false
        }
        return scrollPhase & Self.continuing != 0 || momentumPhase != 0
    }

    public func reset() {
        lock.lock()
        defer { lock.unlock() }
        swallowing = false
        lastActive = 0
    }
}

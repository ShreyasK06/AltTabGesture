import Foundation

/// Extends scroll suppression across a whole scroll/momentum sequence.
///
/// The gate alone only covers the time fingers are down plus a short hold, but momentum
/// scrolling outlasts that, and a scroll that started before the third finger landed would be
/// left half-delivered. Once the gate has swallowed an event, this keeps swallowing the
/// continuation of that sequence until momentum ends, a new scroll begins, or `maxTail`
/// seconds pass since the gate was last active (a fail-open ceiling).
///
/// Phase values are the raw CoreGraphics enums from CGEventTypes.h, as carried by
/// kCGScrollWheelEventScrollPhase (CGScrollPhase: began 1, changed 2, ended 4, cancelled 8,
/// mayBegin 128) and kCGScrollWheelEventMomentumPhase (CGMomentumScrollPhase: begin 1,
/// continue 2, end 3); 0 means none.
/// The event tap callback and the main thread may both touch it, hence the lock.
public final class ScrollSwallowTracker: @unchecked Sendable {
    private static let scrollBegan = 1
    private static let scrollChanged = 2
    private static let scrollEnded = 4
    private static let scrollCancelled = 8
    private static let scrollMayBegin = 128
    private static let momentumEnd = 3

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
        // A scroll's end always passes so apps that saw its begin also see its end.
        // It neither starts nor extends swallowing.
        if scrollPhase == Self.scrollEnded || scrollPhase == Self.scrollCancelled { return false }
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
        if scrollPhase == Self.scrollBegan || scrollPhase == Self.scrollMayBegin {
            swallowing = false
            return false
        }
        if momentumPhase == Self.momentumEnd {
            swallowing = false
            return false
        }
        return scrollPhase == Self.scrollChanged || momentumPhase == 1 || momentumPhase == 2
    }

    public func reset() {
        lock.lock()
        defer { lock.unlock() }
        swallowing = false
        lastActive = 0
    }
}

import Foundation

/// Turns a stream of touch frames into began/step/ended gesture events.
public final class GestureRecognizer {
    private let config: GestureConfig
    private var settleCount = 0
    private var active = false
    private var anchorX: Float = 0
    private var anchorY: Float = 0
    private var startX: Float = 0
    private var startY: Float = 0
    private var startTime: TimeInterval = 0
    private var maxTravel: Float = 0
    private var sawStep = false
    private var backwards = false
    private var prevTime: TimeInterval = 0
    /// Most recent frame with more than three fingers; survives across sessions so the
    /// 4 -> 3 -> 2 lift of a larger gesture never reads as a tap.
    private var lastMoreTime: TimeInterval = -.infinity
    private var lastFrameTime: TimeInterval = 0
    private var lastSessionEnd: TimeInterval = -.infinity

    public init(config: GestureConfig = .init()) {
        self.config = config
    }

    public func process(_ frame: TouchFrame) -> [GestureEvent] {
        lastFrameTime = frame.timestamp
        guard frame.points.count == 3 else {
            if frame.points.count > 3 { lastMoreTime = frame.timestamp }
            return finish(at: frame.timestamp, canTap: frame.points.count < 3)
        }
        let mx = frame.points.reduce(0) { $0 + $1.x } / 3
        let my = frame.points.reduce(0) { $0 + $1.y } / 3

        if settleCount == 0 && !active {
            startTime = frame.timestamp
            backwards = false
            prevTime = frame.timestamp
        } else if frame.timestamp < prevTime {
            backwards = true
        }
        prevTime = max(prevTime, frame.timestamp)

        if !active {
            settleCount += 1
            if settleCount >= config.settleFrames {
                active = true
                anchorX = mx
                anchorY = my
                startX = mx
                startY = my
                maxTravel = 0
                sawStep = false
                return [.began]
            }
            return []
        }

        maxTravel = max(maxTravel, abs(mx - startX), abs(my - startY))
        let dx = mx - anchorX
        let dy = my - anchorY
        // The anchor does not move on frames that produce no step.
        if abs(dx) >= config.stepThreshold, abs(dx) > config.verticalRatio * abs(dy) {
            anchorX = mx
            anchorY = my
            sawStep = true
            let forward = (dx > 0) != config.invertDirection
            return [.step(forward ? .next : .previous)]
        }
        if abs(dy) >= config.verticalStepThreshold, abs(dy) > config.verticalRatio * abs(dx) {
            anchorX = mx
            anchorY = my
            sawStep = true
            let up = (dy > 0) != config.invertVertical
            return [.step(up ? .up : .down)]
        }
        return []
    }

    public func reset() -> [GestureEvent] {
        finish(at: lastFrameTime, canTap: false)
    }

    private func finish(at time: TimeInterval, canTap: Bool) -> [GestureEvent] {
        let wasActive = active
        active = false
        settleCount = 0
        guard wasActive else { return [] }
        let duration = time - startTime
        let isTap = canTap && !sawStep && !backwards && time >= prevTime
            && duration >= 0 && duration <= config.tapMaxDuration
            && startTime - lastMoreTime >= config.tapIgnoreAfterSession
            && maxTravel <= config.tapMaxTravel
            && startTime - lastSessionEnd >= config.tapIgnoreAfterSession
        lastSessionEnd = time
        return isTap ? [.tap, .ended] : [.ended]
    }
}

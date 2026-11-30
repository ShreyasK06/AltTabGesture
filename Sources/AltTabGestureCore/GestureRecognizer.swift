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
    private var sawMore = false
    private var lastFrameTime: TimeInterval = 0
    private var lastSessionEnd: TimeInterval = -.infinity

    public init(config: GestureConfig = .init()) {
        self.config = config
    }

    public func process(_ frame: TouchFrame) -> [GestureEvent] {
        lastFrameTime = frame.timestamp
        guard frame.points.count == 3 else {
            if active, frame.points.count > 3 { sawMore = true }
            return finish(at: frame.timestamp, canTap: frame.points.count < 3)
        }
        let mx = frame.points.reduce(0) { $0 + $1.x } / 3
        let my = frame.points.reduce(0) { $0 + $1.y } / 3

        if !active {
            settleCount += 1
            if settleCount >= config.settleFrames {
                active = true
                anchorX = mx
                anchorY = my
                startX = mx
                startY = my
                startTime = frame.timestamp
                maxTravel = 0
                sawStep = false
                sawMore = false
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
        let isTap = canTap && !sawStep && !sawMore
            && time - startTime <= config.tapMaxDuration
            && maxTravel <= config.tapMaxTravel
            && startTime - lastSessionEnd >= config.tapIgnoreAfterSession
        lastSessionEnd = time
        return isTap ? [.tap, .ended] : [.ended]
    }
}

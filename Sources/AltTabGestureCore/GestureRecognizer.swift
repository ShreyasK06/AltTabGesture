import Foundation

/// Turns a stream of touch frames into began/step/ended gesture events.
public final class GestureRecognizer {
    private let config: GestureConfig
    private var settleCount = 0
    private var active = false
    private var anchorX: Float = 0
    private var anchorY: Float = 0

    public init(config: GestureConfig = .init()) {
        self.config = config
    }

    public func process(_ frame: TouchFrame) -> [GestureEvent] {
        guard frame.points.count == 3 else {
            return reset()
        }
        let mx = frame.points.reduce(0) { $0 + $1.x } / 3
        let my = frame.points.reduce(0) { $0 + $1.y } / 3

        if !active {
            settleCount += 1
            if settleCount >= config.settleFrames {
                active = true
                anchorX = mx
                anchorY = my
                return [.began]
            }
            return []
        }

        let dx = mx - anchorX
        let dy = my - anchorY
        // The anchor deliberately does not move on vertical-dominant frames.
        guard abs(dx) >= config.stepThreshold, abs(dx) > config.verticalRatio * abs(dy) else {
            return []
        }
        anchorX = mx
        anchorY = my
        let forward = (dx > 0) != config.invertDirection
        return [.step(forward ? .next : .previous)]
    }

    public func reset() -> [GestureEvent] {
        let wasActive = active
        active = false
        settleCount = 0
        return wasActive ? [.ended] : []
    }
}

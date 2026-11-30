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

    // A touch episode is a maximal run of non-empty frames. A tap is only reported when the
    // episode ends (a frame with no fingers), so resting fingers can never form one.
    private var inEpisode = false
    private var episodeStart: TimeInterval = 0
    private var episodeLast: TimeInterval = 0
    private var episodeMaxCount = 0
    private var episodeBackwards = false
    private var episodeSessions = 0
    private var runIsTap = false

    public init(config: GestureConfig = .init()) {
        self.config = config
    }

    public func process(_ frame: TouchFrame) -> [GestureEvent] {
        lastFrameTime = frame.timestamp
        let count = frame.points.count
        if count == 0 {
            let tap = episodeIsTap(endingAt: frame.timestamp)
            let events = finish(at: lastFrameTime, canTap: true)
            clearEpisode()
            return tap ? events + [.tap] : events
        }
        noteEpisodeFrame(count: count, time: frame.timestamp)
        guard count == 3 else {
            if count > 3 { lastMoreTime = frame.timestamp }
            return finish(at: frame.timestamp, canTap: count < 3)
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
                episodeSessions += 1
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
        let events = finish(at: lastFrameTime, canTap: false)
        clearEpisode()
        return events
    }

    /// Forgets the previous-session and larger-gesture history (device or clock change). No events.
    public func clearHistory() {
        lastMoreTime = -.infinity
        lastSessionEnd = -.infinity
        clearEpisode()
    }

    private func clearEpisode() {
        inEpisode = false
        episodeMaxCount = 0
        episodeBackwards = false
        episodeSessions = 0
        runIsTap = false
    }

    private func noteEpisodeFrame(count: Int, time: TimeInterval) {
        if !inEpisode {
            inEpisode = true
            episodeStart = time
            episodeLast = time
            episodeMaxCount = 0
            episodeBackwards = false
            episodeSessions = 0
            runIsTap = false
        } else if time < episodeLast {
            episodeBackwards = true
        }
        episodeLast = max(episodeLast, time)
        episodeMaxCount = max(episodeMaxCount, count)
    }

    private func episodeIsTap(endingAt time: TimeInterval) -> Bool {
        // A session still running at the empty frame ends in the same call; judge it first.
        let pendingRun = active ? runQualifies(at: time) : runIsTap
        return inEpisode && pendingRun && episodeSessions == 1 && episodeMaxCount == 3
            && !episodeBackwards && time >= episodeLast
            && episodeLast - episodeStart <= config.tapEpisodeMax
    }

    private func runQualifies(at time: TimeInterval) -> Bool {
        let duration = time - startTime
        return !sawStep && !backwards && time >= prevTime
            && duration >= 0 && duration <= config.tapMaxDuration
            && startTime - lastMoreTime >= config.tapIgnoreAfterSession
            && maxTravel <= config.tapMaxTravel
            && startTime - lastSessionEnd >= config.tapIgnoreAfterSession
    }

    private func finish(at time: TimeInterval, canTap: Bool) -> [GestureEvent] {
        let wasActive = active
        active = false
        settleCount = 0
        guard wasActive else { return [] }
        runIsTap = canTap && runQualifies(at: time)
        lastSessionEnd = time
        return [.ended]
    }
}

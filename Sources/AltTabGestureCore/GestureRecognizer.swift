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

    /// Axis and direction of the last step in this session (nil before the first step), and the
    /// furthest mean position reached in that direction since. Reversals are measured from the peak.
    private enum Axis { case horizontal, vertical }
    private var stepAxis: Axis?
    private var stepSign: Float = 0
    private var peak: Float = 0

    /// Timestamp of the first frame of a 1-2 finger dip inside an active session.
    private var dipStart: TimeInterval?

    /// Number of jump-guard re-anchors so far (a contact swap or an implausible one-frame jump).
    public private(set) var jumpGuardCount = 0
    /// Contact ids and mean of the previous three-finger frame of the active session (nil outside one).
    private var prevIds: Set<Int>?
    private var prevMeanX: Float = 0
    private var prevMeanY: Float = 0

    // A touch episode is a maximal run of non-empty frames. A tap is only reported when the
    // episode ends (a frame with no fingers), so resting fingers can never form one.
    private var inEpisode = false
    private var episodeStart: TimeInterval = 0
    private var episodeLast: TimeInterval = 0
    private var episodeMaxCount = 0
    private var episodeBackwards = false
    private var episodeSessions = 0
    private var runIsTap = false
    private var episodeResumedDip = false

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
            if count > 3 {
                lastMoreTime = frame.timestamp
                return finish(at: frame.timestamp, canTap: false)
            }
            if active {
                guard let start = dipStart else {
                    dipStart = frame.timestamp
                    prevIds = nil
                    return []
                }
                let elapsed = frame.timestamp - start
                if elapsed >= 0, elapsed <= config.dipGraceTime { return [] }
                // A clock that went backwards inside a dip can never expire it, so it ends it now.
                return finish(at: frame.timestamp, canTap: elapsed >= 0)
            }
            return finish(at: frame.timestamp, canTap: true)
        }
        let mx = frame.points.reduce(0) { $0 + $1.x } / 3
        let my = frame.points.reduce(0) { $0 + $1.y } / 3

        // A dip that outlasted the grace period ended the session; this frame starts settling anew.
        var prefix: [GestureEvent] = []
        if active, let start = dipStart {
            let elapsed = frame.timestamp - start
            if elapsed < 0 || elapsed > config.dipGraceTime {
                prefix = finish(at: frame.timestamp, canTap: elapsed >= 0)
            }
        }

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
                stepAxis = nil
                prevIds = Set(frame.points.map(\.id))
                prevMeanX = mx
                prevMeanY = my
                episodeSessions += 1
                return prefix + [.began]
            }
            return prefix
        }

        if dipStart != nil {
            // Fingers came back within the grace period: carry on from the new position, no step.
            // maxTravel is deliberately not updated: an episode that resumed can never be a tap.
            dipStart = nil
            episodeResumedDip = true
            anchorX = mx
            anchorY = my
            peak = stepAxis == .vertical ? my : mx
            prevIds = Set(frame.points.map(\.id))
            prevMeanX = mx
            prevMeanY = my
            return []
        }

        // A contact swap or an implausible one-frame jump (palm, thumb) must not cost steps: re-anchor
        // like a dip resume. Such an episode can never be a tap.
        let ids = Set(frame.points.map(\.id))
        if let previous = prevIds,
           ids != previous
            || abs(mx - prevMeanX) > 3 * config.stepThreshold
            || abs(my - prevMeanY) > 3 * config.verticalStepThreshold {
            jumpGuardCount += 1
            episodeResumedDip = true
            anchorX = mx
            anchorY = my
            peak = mx
            stepAxis = nil
            stepSign = 0
            prevIds = ids
            prevMeanX = mx
            prevMeanY = my
            return []
        }
        prevIds = ids
        prevMeanX = mx
        prevMeanY = my

        maxTravel = max(maxTravel, abs(mx - startX), abs(my - startY))
        let dx = mx - anchorX
        let dy = my - anchorY
        switch stepAxis {
        case .horizontal: peak = stepSign > 0 ? max(peak, mx) : min(peak, mx)
        case .vertical: peak = stepSign > 0 ? max(peak, my) : min(peak, my)
        case nil: break
        }
        // The anchor does not move on frames that produce no step. Continuing in the last direction
        // is measured from the anchor; a reversal is measured from the peak reached since the step.
        var hSign: Float = 0
        var hDistance: Float = 0
        if abs(dx) >= config.stepThreshold, abs(dx) > config.verticalRatio * abs(dy) {
            hSign = dx > 0 ? 1 : -1
            hDistance = abs(dx)
        } else if stepAxis == .horizontal {
            let retreat = (peak - mx) * stepSign
            if retreat >= config.reversalFactor * config.stepThreshold, retreat > config.verticalRatio * abs(dy) {
                hSign = -stepSign
                // Only the travel beyond the reversal margin counts as extra steps.
                hDistance = retreat - (config.reversalFactor - 1) * config.stepThreshold
            }
        }
        if hSign != 0 {
            tookStep(.horizontal, sign: hSign, mx: mx, my: my)
            let event = GestureEvent.step((hSign > 0) != config.invertDirection ? .next : .previous)
            return Array(repeating: event, count: stepCount(hDistance, config.stepThreshold))
        }
        var vSign: Float = 0
        var vDistance: Float = 0
        if abs(dy) >= config.verticalStepThreshold, abs(dy) > config.verticalRatio * abs(dx) {
            vSign = dy > 0 ? 1 : -1
            vDistance = abs(dy)
        } else if stepAxis == .vertical {
            let retreat = (peak - my) * stepSign
            if retreat >= config.reversalFactor * config.verticalStepThreshold, retreat > config.verticalRatio * abs(dx) {
                vSign = -stepSign
                vDistance = retreat - (config.reversalFactor - 1) * config.verticalStepThreshold
            }
        }
        if vSign != 0 {
            tookStep(.vertical, sign: vSign, mx: mx, my: my)
            let event = GestureEvent.step((vSign > 0) != config.invertVertical ? .up : .down)
            return Array(repeating: event, count: stepCount(vDistance, config.verticalStepThreshold))
        }
        return []
    }

    /// Whole thresholds covered by `distance`, at least one and at most `maxStepsPerFrame`.
    private func stepCount(_ distance: Float, _ threshold: Float) -> Int {
        let cap = max(1, config.maxStepsPerFrame)
        let ratio = (distance / threshold).rounded(.down)
        guard ratio.isFinite else { return cap }
        return min(max(Int(min(ratio, Float(cap))), 1), cap)
    }

    private func tookStep(_ axis: Axis, sign: Float, mx: Float, my: Float) {
        anchorX = mx
        anchorY = my
        sawStep = true
        stepAxis = axis
        stepSign = sign
        peak = axis == .horizontal ? mx : my
    }

    /// True while an active session is riding out a drop to one or two fingers.
    public var isInDip: Bool { active && dipStart != nil }

    /// Ends a session that is in a dip right now (the caller's wall-clock timer fired because no
    /// further frames arrived). Never a tap. No-op when no dip is in progress.
    public func expireDip() -> [GestureEvent] {
        guard isInDip else { return [] }
        return finish(at: lastFrameTime, canTap: false)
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
        dipStart = nil
        prevIds = nil
        clearEpisode()
    }

    private func clearEpisode() {
        inEpisode = false
        episodeMaxCount = 0
        episodeBackwards = false
        episodeSessions = 0
        runIsTap = false
        episodeResumedDip = false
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
            episodeResumedDip = false
        } else if time < episodeLast {
            episodeBackwards = true
        }
        episodeLast = max(episodeLast, time)
        episodeMaxCount = max(episodeMaxCount, count)
    }

    private func episodeIsTap(endingAt time: TimeInterval) -> Bool {
        // A session still running at the empty frame ends in the same call; judge it first.
        let pendingRun = active ? runQualifies(at: dipStart ?? time) : runIsTap
        return inEpisode && pendingRun && episodeSessions == 1 && episodeMaxCount == 3
            && !episodeResumedDip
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
        // A session that dipped and never recovered effectively ended when the fingers first lifted.
        let endTime = dipStart ?? time
        active = false
        settleCount = 0
        dipStart = nil
        prevIds = nil
        guard wasActive else { return [] }
        runIsTap = canTap && runQualifies(at: endTime)
        lastSessionEnd = endTime
        return [.ended]
    }
}

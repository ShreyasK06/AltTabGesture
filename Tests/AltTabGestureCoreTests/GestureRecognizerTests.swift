import Foundation
import Testing
@testable import AltTabGestureCore

private func frame(_ n: Int, x: Float = 0.5, y: Float = 0.5, t: TimeInterval = 0) -> TouchFrame {
    TouchFrame(timestamp: t, points: (0..<n).map { TouchPoint(id: $0, x: x, y: y) })
}

private func settled(_ r: GestureRecognizer, x: Float = 0.5, y: Float = 0.5) -> [[GestureEvent]] {
    (0..<GestureConfig().settleFrames).map { _ in r.process(frame(3, x: x, y: y)) }
}

@Suite struct GestureRecognizerTests {
    @Test func rightSwipeEmitsBeganThenNext() {
        let r = GestureRecognizer()
        let out = settled(r)
        #expect(out.dropLast().allSatisfy { $0.isEmpty })
        #expect(out.last == [.began])
        #expect(r.process(frame(3, x: 0.59)) == [.step(.next)])
    }

    @Test func leftSwipeEmitsPrevious() {
        let r = GestureRecognizer()
        _ = settled(r)
        #expect(r.process(frame(3, x: 0.41)) == [.step(.previous)])
    }

    @Test func continuedSwipeEmitsMultipleSteps() {
        let r = GestureRecognizer()
        _ = settled(r)
        #expect(r.process(frame(3, x: 0.59)) == [.step(.next)])
        #expect(r.process(frame(3, x: 0.68)) == [.step(.next)])
    }

    @Test func liftingAFingerEnds() {
        let r = GestureRecognizer()
        _ = settled(r)
        // Lift at t: 1 so the touch is too slow to count as a tap; the dip outlasts the grace period.
        #expect(r.process(frame(2, t: 1)).isEmpty)
        #expect(r.process(frame(2, t: 1.2)) == [.ended])
    }

    @Test func fourFingersEndsWithoutStep() {
        let r = GestureRecognizer()
        _ = settled(r)
        #expect(r.process(frame(4, x: 0.9)) == [.ended])
    }

    @Test func twoFingerScrollNeverBegins() {
        let r = GestureRecognizer()
        for i in 0..<100 {
            #expect(r.process(frame(2, x: Float(i) * 0.01)).isEmpty)
        }
    }

    @Test func briefThirdTouchIgnored() {
        let r = GestureRecognizer()
        for _ in 0..<(GestureConfig().settleFrames - 1) {
            #expect(r.process(frame(3)).isEmpty)
        }
        #expect(r.process(frame(2)).isEmpty)
        // Settle counter must have been zeroed: a partial run must not begin.
        for _ in 0..<(GestureConfig().settleFrames - 1) {
            #expect(r.process(frame(3)).isEmpty)
        }
        #expect(r.process(frame(3)) == [.began])
    }

    @Test func newSessionAfterEndedNeedsFullSettle() {
        let r = GestureRecognizer()
        _ = settled(r)
        // Lift at t: 1 so the touch is too slow to count as a tap; the dip outlasts the grace period.
        #expect(r.process(frame(2, t: 1)).isEmpty)
        #expect(r.process(frame(2, t: 1.2)) == [.ended])
        for _ in 0..<(GestureConfig().settleFrames - 1) {
            #expect(r.process(frame(3)).isEmpty)
        }
        #expect(r.process(frame(3)) == [.began])
    }

    @Test func subThresholdMovementIgnored() {
        let r = GestureRecognizer()
        _ = settled(r)
        #expect(r.process(frame(3, x: 0.55, y: 0.6)).isEmpty)
        #expect(r.process(frame(3, x: 0.55, y: 0.4)).isEmpty)
        // Anchor stayed at (0.5, 0.5): a pure horizontal move from it steps.
        #expect(r.process(frame(3, x: 0.59, y: 0.5)) == [.step(.next)])
        // Sub-threshold movement after a step is also ignored and leaves the anchor.
        #expect(r.process(frame(3, x: 0.64, y: 0.58)).isEmpty)
        #expect(r.process(frame(3, x: 0.68, y: 0.5)) == [.step(.next)])
    }

    @Test func verticalUpAndDownStep() {
        let r = GestureRecognizer()
        _ = settled(r)
        #expect(r.process(frame(3, y: 0.63)) == [.step(.up)])
        let r2 = GestureRecognizer()
        _ = settled(r2)
        #expect(r2.process(frame(3, y: 0.37)) == [.step(.down)])
    }

    @Test func verticalBelowThresholdEmitsNothing() {
        let r = GestureRecognizer()
        _ = settled(r)
        #expect(r.process(frame(3, y: 0.60)).isEmpty)
    }

    @Test func invertVerticalSwaps() {
        let r = GestureRecognizer(config: GestureConfig(invertVertical: true))
        _ = settled(r)
        #expect(r.process(frame(3, y: 0.63)) == [.step(.down)])
        #expect(r.process(frame(3, y: 0.50)) == [.step(.up)])
    }

    @Test func diagonalHorizontalDominantStepsOnlyHorizontal() {
        let r = GestureRecognizer()
        _ = settled(r)
        let out = r.process(frame(3, x: 0.7, y: 0.63))
        #expect(!out.isEmpty)
        #expect(out.allSatisfy { $0 == .step(.next) })
    }

    @Test func diagonalVerticalDominantStepsOnlyVertical() {
        let r = GestureRecognizer()
        _ = settled(r)
        #expect(r.process(frame(3, x: 0.59, y: 0.7)) == [.step(.up)])
    }

    @Test func exactTieAboveBothThresholdsEmitsNothing() {
        let r = GestureRecognizer()
        _ = settled(r, x: 0.25, y: 0.25)
        #expect(r.process(frame(3, x: 0.5, y: 0.5)).isEmpty)
    }

    @Test func anchorMovesAfterVerticalStep() {
        let r = GestureRecognizer()
        _ = settled(r)
        #expect(r.process(frame(3, y: 0.63)) == [.step(.up)])
        #expect(r.process(frame(3, y: 0.63)).isEmpty)
        #expect(r.process(frame(3, y: 0.76)) == [.step(.up)])
    }

    @Test func dxEqualToThresholdSteps() {
        let r = GestureRecognizer(config: GestureConfig(stepThreshold: 0.25))
        _ = settled(r, x: 0.25, y: 0.5)
        #expect(r.process(frame(3, x: 0.5, y: 0.5)) == [.step(.next)])
    }

    @Test func dxEqualToVerticalRatioTimesDyDoesNotStep() {
        let r = GestureRecognizer(config: GestureConfig(stepThreshold: 0.25))
        _ = settled(r, x: 0.25, y: 0.25)
        #expect(r.process(frame(3, x: 0.5, y: 0.5)).isEmpty)
    }

    @Test func dyEqualToVerticalStepThresholdSteps() {
        let r = GestureRecognizer(config: GestureConfig(verticalStepThreshold: 0.25))
        _ = settled(r, x: 0.25, y: 0.25)
        #expect(r.process(frame(3, x: 0.25, y: 0.5)) == [.step(.up)])
        let r2 = GestureRecognizer(config: GestureConfig(verticalStepThreshold: 0.25))
        _ = settled(r2, x: 0.25, y: 0.5)
        #expect(r2.process(frame(3, x: 0.25, y: 0.25)) == [.step(.down)])
    }

    @Test func dyJustBelowVerticalStepThresholdDoesNotStep() {
        let r = GestureRecognizer(config: GestureConfig(verticalStepThreshold: 0.25))
        _ = settled(r, x: 0.25, y: 0.25)
        #expect(r.process(frame(3, x: 0.25, y: 0.4999)).isEmpty)
    }

    @Test func invertDirectionSwapsSteps() {
        let r = GestureRecognizer(config: GestureConfig(invertDirection: true))
        _ = settled(r)
        #expect(r.process(frame(3, x: 0.59)) == [.step(.previous)])
        #expect(r.process(frame(3, x: 0.50)) == [.step(.next)])
    }

    @Test func resetEndsActiveSession() {
        let r = GestureRecognizer()
        _ = settled(r)
        #expect(r.reset() == [.ended])
        #expect(r.reset().isEmpty)
    }

    // MARK: tap

    private func tapSession(_ r: GestureRecognizer, start: TimeInterval = 0, duration: TimeInterval = 0.15,
                            drift: Float = 0.01, endCount: Int = 2) -> [GestureEvent] {
        for _ in 0..<GestureConfig().settleFrames { _ = r.process(frame(3, t: start)) }
        _ = r.process(frame(3, x: 0.5 + drift / 2, t: start + duration / 2))
        _ = r.process(frame(3, x: 0.5 + drift, t: start + duration - 0.01))
        let lift = r.process(frame(endCount, t: start + duration))
        // The tap is only reported once every finger is off the pad.
        let zero = endCount == 0 ? [] : r.process(frame(0, t: start + duration + 0.01))
        return lift + zero
    }

    @Test func tapEndsWithTapThenEndedTwoFingers() {
        #expect(tapSession(GestureRecognizer()) == [.ended, .tap])
    }

    @Test func tapEndsWithTapThenEndedZeroFingers() {
        #expect(tapSession(GestureRecognizer(), endCount: 0) == [.ended, .tap])
    }

    @Test func slowTouchIsNotATap() {
        #expect(tapSession(GestureRecognizer(), duration: 0.31) == [.ended])
    }

    @Test func durationExactlyAtLimitIsATap() {
        #expect(tapSession(GestureRecognizer(), duration: 0.30) == [.ended, .tap])
    }

    @Test func travelBeyondLimitIsNotATap() {
        #expect(tapSession(GestureRecognizer(), drift: 0.04) == [.ended])
    }

    @Test func travelExactlyAtLimitIsATap() {
        let r = GestureRecognizer(config: GestureConfig(stepThreshold: 10, verticalStepThreshold: 10, tapMaxTravel: 0.25))
        for _ in 0..<3 { _ = r.process(frame(3, x: 0.5, t: 0)) }
        _ = r.process(frame(3, x: 0.75, t: 0.1))
        #expect(r.process(frame(2, t: 0.2)).isEmpty)
        #expect(r.process(frame(0, t: 0.21)) == [.ended, .tap])
    }

    @Test func verticalTravelBeyondLimitIsNotATap() {
        let r = GestureRecognizer()
        _ = settled(r)
        _ = r.process(frame(3, y: 0.54, t: 0.1))
        #expect(r.process(frame(2, t: 0.2)).isEmpty)
        #expect(r.process(frame(2, t: 0.35)) == [.ended])
        #expect(!r.process(frame(0, t: 0.4)).contains(.tap))
    }

    @Test func sessionWithStepIsNotATap() {
        let r = GestureRecognizer()
        _ = settled(r)
        #expect(r.process(frame(3, x: 0.59, t: 0.1)) == [.step(.next)])
        #expect(r.process(frame(2, x: 0.59, t: 0.15)).isEmpty)
        #expect(r.process(frame(2, x: 0.59, t: 0.3)) == [.ended])
        #expect(!r.process(frame(0, t: 0.35)).contains(.tap))
    }

    @Test func fourFingersDuringSessionIsNotATap() {
        let r = GestureRecognizer()
        _ = settled(r)
        #expect(r.process(frame(4, t: 0.05)) == [.ended])
        #expect(r.process(frame(2, t: 0.1)).isEmpty)
    }

    @Test func fourFingersThenBackToThreeThenLiftIsNotATap() {
        let r = GestureRecognizer()
        for _ in 0..<3 { _ = r.process(frame(3, t: 0)) }
        _ = r.process(frame(4, t: 0.05))
        for _ in 0..<3 { _ = r.process(frame(3, t: 0.06)) }
        #expect(r.process(frame(2, t: 0.1)).isEmpty)
        #expect(r.process(frame(2, t: 0.25)) == [.ended])
    }

    @Test func resetNeverTaps() {
        let r = GestureRecognizer()
        _ = settled(r)
        #expect(r.reset() == [.ended])
    }

    @Test func twoFingerOnlySequenceEmitsNothing() {
        let r = GestureRecognizer()
        for i in 0..<10 { #expect(r.process(frame(2, t: Double(i) * 0.01)).isEmpty) }
        #expect(r.process(frame(0, t: 0.2)).isEmpty)
    }

    @Test func tapSoonAfterPreviousSessionIsIgnored() {
        let r = GestureRecognizer()
        #expect(tapSession(r, start: 0, duration: 0.1) == [.ended, .tap])
        #expect(tapSession(r, start: 0.3, duration: 0.1) == [.ended])
    }

    @Test func tapAfterIgnoreWindowIsATap() {
        let r = GestureRecognizer()
        #expect(tapSession(r, start: 0, duration: 0.1) == [.ended, .tap])
        #expect(tapSession(r, start: 0.6, duration: 0.1) == [.ended, .tap])
    }

    @Test func tapSoonAfterResetIsIgnored() {
        let r = GestureRecognizer()
        for _ in 0..<3 { _ = r.process(frame(3, t: 1.0)) }
        _ = r.reset()
        #expect(tapSession(r, start: 1.2, duration: 0.1) == [.ended])
    }

    // MARK: tap false-positive guards

    private func releaseFrom(_ r: GestureRecognizer, fingers: Int, heldFrames: Int = 5) -> [GestureEvent] {
        _ = r.process(frame(fingers, t: 0))
        for i in 0..<heldFrames { _ = r.process(frame(3, t: 0.02 + Double(i) * 0.02)) }
        return r.process(frame(2, t: 0.15)) + r.process(frame(0, t: 0.16))
    }

    @Test func fourFingerReleaseIsNotATap() {
        #expect(releaseFrom(GestureRecognizer(), fingers: 4) == [.ended])
    }

    @Test func fiveFingerReleaseIsNotATap() {
        #expect(releaseFrom(GestureRecognizer(), fingers: 5) == [.ended])
    }

    @Test func realTapHalfSecondAfterFourFingerReleaseIsATap() {
        let r = GestureRecognizer()
        #expect(releaseFrom(r, fingers: 4) == [.ended])
        #expect(tapSession(r, start: 0.65, duration: 0.1) == [.ended, .tap])
    }

    @Test func negativeDurationIsNotATap() {
        let r = GestureRecognizer()
        for _ in 0..<3 { _ = r.process(frame(3, t: 5)) }
        #expect(r.process(frame(2, t: 1)).isEmpty)
        #expect(r.process(frame(2, t: 1.2)) == [.ended])
    }

    @Test func backwardsTimestampMidSessionIsNotATap() {
        let r = GestureRecognizer()
        for _ in 0..<3 { _ = r.process(frame(3, t: 1.0)) }
        _ = r.process(frame(3, t: 1.1))
        _ = r.process(frame(3, t: 1.05))
        #expect(r.process(frame(2, t: 1.2)).isEmpty)
        #expect(r.process(frame(2, t: 1.4)) == [.ended])
    }

    @Test func durationMeasuredFromFirstSettleFrame() {
        func run(lift: TimeInterval) -> [GestureEvent] {
            let r = GestureRecognizer()
            _ = r.process(frame(3, t: 0))
            _ = r.process(frame(3, t: 0.1))
            _ = r.process(frame(3, t: 0.2))
            return r.process(frame(2, t: lift)) + r.process(frame(0, t: lift + 0.01))
        }
        #expect(run(lift: 0.30) == [.ended, .tap])
        #expect(run(lift: 0.31) == [.ended])
    }

    @Test func settleStartBoundaryExactFloats() {
        let r = GestureRecognizer(config: GestureConfig(tapMaxDuration: 0.5, tapEpisodeMax: 5))
        _ = r.process(frame(3, t: 1.0))
        _ = r.process(frame(3, t: 1.25))
        _ = r.process(frame(3, t: 1.375))
        #expect(r.process(frame(2, t: 1.5)) + r.process(frame(0, t: 1.51)) == [.ended, .tap])
        let r2 = GestureRecognizer(config: GestureConfig(tapMaxDuration: 0.5, tapEpisodeMax: 5))
        _ = r2.process(frame(3, t: 1.0))
        _ = r2.process(frame(3, t: 1.25))
        _ = r2.process(frame(3, t: 1.375))
        #expect(r2.process(frame(2, t: 1.625)) + r2.process(frame(0, t: 1.63)) == [.ended])
    }

    // MARK: tap episodes

    /// Feeds (finger count, time) frames and returns all events in order.
    private func feed(_ r: GestureRecognizer, _ steps: [(Int, TimeInterval)]) -> [GestureEvent] {
        steps.flatMap { r.process(frame($0.0, t: $0.1)) }
    }

    private func clean(_ t: TimeInterval) -> [(Int, TimeInterval)] {
        [(1, t), (2, t + 0.02), (3, t + 0.04), (3, t + 0.06), (3, t + 0.08), (3, t + 0.10),
         (2, t + 0.12), (1, t + 0.14), (0, t + 0.16)]
    }

    @Test func restingThumbThenTwoFingerTapIsNotATap() {
        let r = GestureRecognizer()
        // 1 -> 3 -> 1 with a thumb resting for a long time.
        let out = feed(r, [(1, 0), (1, 0.5), (1, 1.0), (3, 1.02), (3, 1.04), (3, 1.06), (3, 1.08), (1, 1.1), (1, 2.0), (0, 2.1)])
        #expect(!out.contains(.tap))
    }

    @Test func thirdFingerBrushingTwoRestingIsNotATap() {
        let r = GestureRecognizer()
        let out = feed(r, [(2, 0), (2, 0.5), (3, 0.52), (3, 0.54), (3, 0.56), (3, 0.58), (2, 0.6), (2, 1.5), (0, 1.6)])
        #expect(!out.contains(.tap))
    }

    @Test func threeToTwoThenLongHoldIsNotATap() {
        let r = GestureRecognizer()
        let out = feed(r, [(3, 0), (3, 0.02), (3, 0.04), (3, 0.06), (2, 0.1), (2, 0.4), (2, 0.9), (0, 1.0)])
        #expect(!out.contains(.tap))
    }

    @Test func oneRestingFingerThenTwoFingerTapIsNotATap() {
        let r = GestureRecognizer()
        let out = feed(r, [(1, 0), (1, 0.4), (2, 0.42), (2, 0.5), (1, 0.55), (1, 1.2), (0, 1.3)])
        #expect(!out.contains(.tap))
    }

    @Test func cleanRampTapsExactlyOnceOnZeroFrame() {
        let r = GestureRecognizer()
        let steps = clean(0)
        let before = feed(r, Array(steps.dropLast()))
        #expect(!before.contains(.tap))
        // The lift is a dip within the grace period, so the session ends on the zero frame, in the same call.
        #expect(!before.contains(.ended))
        #expect(r.process(frame(0, t: 0.16)) == [.ended, .tap])
    }

    @Test func episodeBoundaryIsInclusive() {
        let cfg = GestureConfig(tapMaxDuration: 0.5, tapEpisodeMax: 1.0)
        let r = GestureRecognizer(config: cfg)
        let ok = feed(r, [(1, 0), (3, 0.25), (3, 0.375), (3, 0.5), (2, 0.625), (1, 1.0), (0, 1.25)])
        #expect(ok.filter { $0 == .tap }.count == 1)
        let r2 = GestureRecognizer(config: cfg)
        let late = feed(r2, [(1, 0), (3, 0.25), (3, 0.375), (3, 0.5), (2, 0.625), (1, 1.125), (0, 1.25)])
        #expect(!late.contains(.tap))
    }

    @Test func secondCleanTapAfterIgnoreWindowTapsAgain() {
        let r = GestureRecognizer()
        #expect(feed(r, clean(0)).filter { $0 == .tap }.count == 1)
        #expect(feed(r, clean(1.0)).filter { $0 == .tap }.count == 1)
    }

    @Test func swipeEpisodeNeverTaps() {
        let r = GestureRecognizer()
        let out = feed(r, [(3, 0), (3, 0.02), (3, 0.04), (3, 0.06)]) + r.process(frame(3, x: 0.59, t: 0.1))
            + feed(r, [(2, 0.12), (0, 0.14)])
        #expect(out.contains(.step(.next)))
        #expect(!out.contains(.tap))
    }

    @Test func firstEpisodeAfterConstructionCanTap() {
        let r = GestureRecognizer()
        #expect(feed(r, clean(100)).contains(.tap))
    }

    @Test func gapWithoutZeroFrameNeverTaps() {
        let r = GestureRecognizer()
        let out = feed(r, [(3, 0), (3, 0.02), (3, 0.04), (2, 0.06), (3, 0.5), (3, 0.52), (3, 0.54), (1, 0.6)])
        #expect(!out.contains(.tap))
    }

    @Test func resetClearsEpisodeAndNeverTaps() {
        let r = GestureRecognizer()
        _ = feed(r, [(1, 0), (3, 0.02), (3, 0.04), (3, 0.06), (2, 0.08)])
        _ = r.reset()
        #expect(r.process(frame(0, t: 0.1)).isEmpty)
    }

    @Test func clearHistoryForgetsPreviousSession() {
        let r = GestureRecognizer()
        #expect(feed(r, clean(0)).contains(.tap))
        r.clearHistory()
        #expect(feed(r, clean(0.3)).contains(.tap))
    }

    @Test func fourFingerBeforeSessionWithinWindowIsNotATap() {
        let r = GestureRecognizer()
        let out = feed(r, [(1, 0), (4, 0.02), (3, 0.04), (3, 0.06), (3, 0.08), (3, 0.1), (2, 0.12), (0, 0.14)])
        #expect(!out.contains(.tap))
    }

    // MARK: direction reversal from the peak

    @Test func horizontalOvershootThenReverseSteps() {
        let r = GestureRecognizer()
        _ = settled(r)
        #expect(r.process(frame(3, x: 0.59)) == [.step(.next)])
        #expect(r.process(frame(3, x: 0.65)).isEmpty)
        // Net displacement from the anchor is only -0.05, but the retreat from the peak is 0.11 (>= 1.25 * 0.08).
        #expect(r.process(frame(3, x: 0.54)) == [.step(.previous)])
    }

    @Test func verticalOvershootThenReverseSteps() {
        let r = GestureRecognizer()
        _ = settled(r)
        #expect(r.process(frame(3, y: 0.63)) == [.step(.up)])
        #expect(r.process(frame(3, y: 0.70)).isEmpty)
        #expect(r.process(frame(3, y: 0.54)) == [.step(.down)])
    }

    @Test func forwardStepStillWorksAfterOvershoot() {
        let r = GestureRecognizer()
        _ = settled(r)
        #expect(r.process(frame(3, x: 0.59)) == [.step(.next)])
        #expect(r.process(frame(3, x: 0.65)).isEmpty)
        #expect(r.process(frame(3, x: 0.68)) == [.step(.next)])
    }

    @Test func reverseThenForwardAgain() {
        let r = GestureRecognizer()
        _ = settled(r)
        #expect(r.process(frame(3, x: 0.59)) == [.step(.next)])
        #expect(r.process(frame(3, x: 0.65)).isEmpty)
        #expect(r.process(frame(3, x: 0.54)) == [.step(.previous)])
        #expect(r.process(frame(3, x: 0.66)) == [.step(.next)])
    }

    @Test func retreatSmallerThanThresholdFromPeakEmitsNothing() {
        let r = GestureRecognizer()
        _ = settled(r)
        #expect(r.process(frame(3, x: 0.59)) == [.step(.next)])
        #expect(r.process(frame(3, x: 0.65)).isEmpty)
        #expect(r.process(frame(3, x: 0.56)).isEmpty)
    }

    @Test func diagonalRetreatWhereOtherAxisDominatesEmitsNoHorizontalStep() {
        let r = GestureRecognizer(config: GestureConfig(verticalStepThreshold: 0.5))
        _ = settled(r)
        #expect(r.process(frame(3, x: 0.59)) == [.step(.next)])
        #expect(r.process(frame(3, x: 0.65)).isEmpty)
        // Retreat 0.12 from the peak, but the vertical move (0.2) dominates and is below its own threshold.
        #expect(r.process(frame(3, x: 0.53, y: 0.70)).isEmpty)
    }

    @Test func reversalBoundaryHorizontalExactFloats() {
        let cfg = GestureConfig(stepThreshold: 0.25, reversalFactor: 1.5)
        let r = GestureRecognizer(config: cfg)
        _ = settled(r, x: 0.25, y: 0.5)
        #expect(r.process(frame(3, x: 0.5, y: 0.5)) == [.step(.next)])
        #expect(r.process(frame(3, x: 0.6875, y: 0.5)).isEmpty)
        // Retreat exactly 1.5 * 0.25 = 0.375 from the peak.
        #expect(r.process(frame(3, x: 0.3125, y: 0.5)) == [.step(.previous)])
        let r2 = GestureRecognizer(config: cfg)
        _ = settled(r2, x: 0.25, y: 0.5)
        _ = r2.process(frame(3, x: 0.5, y: 0.5))
        _ = r2.process(frame(3, x: 0.6875, y: 0.5))
        #expect(r2.process(frame(3, x: 0.3126, y: 0.5)).isEmpty)
    }

    @Test func reversalBoundaryVerticalExactFloats() {
        let cfg = GestureConfig(verticalStepThreshold: 0.25, reversalFactor: 1.5)
        let r = GestureRecognizer(config: cfg)
        _ = settled(r, x: 0.5, y: 0.25)
        #expect(r.process(frame(3, x: 0.5, y: 0.5)) == [.step(.up)])
        #expect(r.process(frame(3, x: 0.5, y: 0.6875)).isEmpty)
        #expect(r.process(frame(3, x: 0.5, y: 0.3125)) == [.step(.down)])
        let r2 = GestureRecognizer(config: cfg)
        _ = settled(r2, x: 0.5, y: 0.25)
        _ = r2.process(frame(3, x: 0.5, y: 0.5))
        _ = r2.process(frame(3, x: 0.5, y: 0.6875))
        #expect(r2.process(frame(3, x: 0.5, y: 0.3126)).isEmpty)
    }

    @Test func driftThenRelaxEmitsNothing() {
        let r = GestureRecognizer()
        _ = settled(r)
        #expect(r.process(frame(3, x: 0.59)) == [.step(.next)])
        #expect(r.process(frame(3, x: 0.66)).isEmpty)
        // Fingers relax back by exactly one forward threshold: below the 1.25x reversal threshold.
        #expect(r.process(frame(3, x: 0.58)).isEmpty)
    }

    @Test func verticalReversalAfterHorizontalStepAndBack() {
        let r = GestureRecognizer()
        _ = settled(r)
        #expect(r.process(frame(3, x: 0.59)) == [.step(.next)])
        #expect(r.process(frame(3, x: 0.59, y: 0.63)) == [.step(.up)])
        #expect(r.process(frame(3, x: 0.59, y: 0.70)).isEmpty)
        #expect(r.process(frame(3, x: 0.59, y: 0.54)) == [.step(.down)])
        #expect(r.process(frame(3, x: 0.50, y: 0.54)) == [.step(.previous)])
    }

    @Test func invertDirectionWithReversal() {
        let r = GestureRecognizer(config: GestureConfig(invertDirection: true))
        _ = settled(r)
        #expect(r.process(frame(3, x: 0.59)) == [.step(.previous)])
        #expect(r.process(frame(3, x: 0.65)).isEmpty)
        #expect(r.process(frame(3, x: 0.54)) == [.step(.next)])
    }

    // MARK: finger-count dips

    @Test func shortDipWithinGraceKeepsSession() {
        let r = GestureRecognizer()
        _ = settled(r)
        #expect(r.process(frame(2, t: 0.05)).isEmpty)
        #expect(r.process(frame(3, t: 0.10)).isEmpty)
        #expect(r.process(frame(3, x: 0.59, t: 0.12)) == [.step(.next)])
    }

    @Test func dipLongerThanGraceEnds() {
        let r = GestureRecognizer()
        _ = settled(r)
        #expect(r.process(frame(1, t: 0.05)).isEmpty)
        #expect(r.process(frame(1, t: 0.15)).isEmpty)
        #expect(r.process(frame(1, t: 0.18)) == [.ended])
    }

    @Test func dipExactlyAtGraceStillResumes() {
        let r = GestureRecognizer(config: GestureConfig(dipGraceTime: 0.25))
        _ = settled(r)
        #expect(r.process(frame(2, t: 0.25)).isEmpty)
        #expect(r.process(frame(3, t: 0.5)).isEmpty)
        #expect(r.process(frame(3, x: 0.59, t: 0.55)) == [.step(.next)])
    }

    @Test func threeFingerFrameAfterExpiredDipEndsThenSettles() {
        let r = GestureRecognizer()
        _ = settled(r)
        #expect(r.process(frame(2, t: 0.05)).isEmpty)
        #expect(r.process(frame(3, t: 0.5)) == [.ended])
        #expect(r.process(frame(3, t: 0.52)).isEmpty)
        #expect(r.process(frame(3, t: 0.54)) == [.began])
    }

    @Test func resumeAfterDipDoesNotStepOnShiftedMean() {
        let r = GestureRecognizer()
        _ = settled(r)
        #expect(r.process(frame(2, x: 0.7, t: 0.05)).isEmpty)
        #expect(r.process(frame(3, x: 0.7, t: 0.1)).isEmpty)
        #expect(r.process(frame(3, x: 0.7, t: 0.11)).isEmpty)
        #expect(r.process(frame(3, x: 0.79, t: 0.12)) == [.step(.next)])
    }

    @Test func dipThenDirectionReversalWorks() {
        let r = GestureRecognizer()
        _ = settled(r)
        #expect(r.process(frame(3, x: 0.59, t: 0.02)) == [.step(.next)])
        #expect(r.process(frame(3, x: 0.65, t: 0.04)).isEmpty)
        #expect(r.process(frame(1, x: 0.65, t: 0.05)).isEmpty)
        #expect(r.process(frame(3, x: 0.65, t: 0.08)).isEmpty)
        #expect(r.process(frame(3, x: 0.54, t: 0.10)) == [.step(.previous)])
    }

    @Test func zeroFingersDuringDipEndsImmediately() {
        let r = GestureRecognizer()
        _ = settled(r)
        #expect(r.process(frame(2, t: 0.5)).isEmpty)
        // Too slow to be a tap, so only .ended.
        #expect(r.process(frame(0, t: 0.55)) == [.ended])
    }

    @Test func fourFingersDuringDipEndsImmediatelyAndIsNotATap() {
        let r = GestureRecognizer()
        _ = settled(r)
        #expect(r.process(frame(2, t: 0.05)).isEmpty)
        #expect(r.process(frame(4, t: 0.06)) == [.ended])
        #expect(r.process(frame(0, t: 0.08)).isEmpty)
    }

    @Test func dipNeverProducesTapOnItsOwn() {
        let r = GestureRecognizer()
        _ = settled(r)
        #expect(r.process(frame(2, t: 0.05)).isEmpty)
        #expect(r.process(frame(1, t: 0.07)).isEmpty)
        let out = feed(GestureRecognizer(), [(2, 0), (1, 0.02), (2, 0.04)])
        #expect(out.isEmpty)
    }

    @Test func lingeringTwoFingersEndsAfterGrace() {
        let r = GestureRecognizer()
        _ = settled(r)
        #expect(r.process(frame(2, t: 0.05)).isEmpty)
        #expect(r.process(frame(2, t: 0.2)) == [.ended])
    }

    @Test func sessionWithResumedDipIsNotATapEvenIfQuick() {
        // Decision: an episode that dipped and resumed is never a tap, to avoid a false Command+W.
        let r = GestureRecognizer()
        let out = feed(r, [(3, 0), (3, 0.02), (3, 0.04), (2, 0.06), (3, 0.08), (3, 0.1), (2, 0.12), (1, 0.14), (0, 0.16)])
        #expect(out.filter { $0 == .ended }.count == 1)
        #expect(!out.contains(.tap))
    }

    @Test func plainLiftStillTapsWithGrace() {
        let r = GestureRecognizer()
        let out = feed(r, [(3, 0), (3, 0.02), (3, 0.04), (3, 0.06), (2, 0.08), (1, 0.1), (0, 0.12)])
        #expect(out == [.began, .ended, .tap])
    }

    @Test func resetClearsDip() {
        let r = GestureRecognizer()
        _ = settled(r)
        #expect(r.process(frame(2, t: 0.05)).isEmpty)
        #expect(r.reset() == [.ended])
        for _ in 0..<2 { #expect(r.process(frame(3, t: 5)).isEmpty) }
        #expect(r.process(frame(3, t: 5)) == [.began])
        #expect(r.process(frame(3, t: 5.5)).isEmpty)
    }

    @Test func clearHistoryClearsDip() {
        let r = GestureRecognizer()
        _ = settled(r)
        #expect(r.process(frame(2, t: 0.05)).isEmpty)
        r.clearHistory()
        // Session stays active; the dip is forgotten, so this late frame is not an expired resume.
        #expect(r.process(frame(3, t: 5)).isEmpty)
        #expect(r.process(frame(3, x: 0.59, t: 5.01)) == [.step(.next)])
    }

    @Test func dipBeforeSessionBeganResetsSettle() {
        let r = GestureRecognizer()
        #expect(r.process(frame(3, t: 0)).isEmpty)
        #expect(r.process(frame(3, t: 0.02)).isEmpty)
        #expect(r.process(frame(2, t: 0.04)).isEmpty)
        #expect(r.process(frame(3, t: 0.06)).isEmpty)
        #expect(r.process(frame(3, t: 0.08)).isEmpty)
        #expect(r.process(frame(3, t: 0.1)) == [.began])
    }

    // MARK: dip expiry

    @Test func backwardsTimestampInsideDipEndsWithoutTap() {
        let r = GestureRecognizer()
        _ = settled(r)
        #expect(r.process(frame(2, t: 0.1)).isEmpty)
        #expect(r.process(frame(1, t: 0.05)) == [.ended])
        #expect(!r.process(frame(0, t: 0.2)).contains(.tap))
    }

    @Test func backwardsTimestampOnResumeFrameEndsThenSettles() {
        let r = GestureRecognizer()
        _ = settled(r)
        #expect(r.process(frame(2, t: 0.1)).isEmpty)
        #expect(r.process(frame(3, t: 0.05)) == [.ended])
    }

    @Test func frozenTimestampsStayInsideGrace() {
        let r = GestureRecognizer()
        _ = settled(r)
        #expect(r.process(frame(2, t: 0.1)).isEmpty)
        #expect(r.process(frame(2, t: 0.1)).isEmpty)
        #expect(r.isInDip)
    }

    @Test func expireDipEndsOnceWithoutTap() {
        let r = GestureRecognizer()
        _ = settled(r)
        #expect(!r.isInDip)
        #expect(r.process(frame(2, t: 0.05)).isEmpty)
        #expect(r.isInDip)
        #expect(r.expireDip() == [.ended])
        #expect(!r.isInDip)
        #expect(r.expireDip().isEmpty)
        #expect(!r.process(frame(0, t: 0.07)).contains(.tap))
    }

    @Test func expireDipIsNoOpWhenNotInDip() {
        let r = GestureRecognizer()
        #expect(r.expireDip().isEmpty)
        _ = settled(r)
        #expect(r.expireDip().isEmpty)
        // The session is untouched.
        #expect(r.process(frame(3, x: 0.59)) == [.step(.next)])
    }

    @Test func afterExpireDipANewRunMustSettle() {
        let r = GestureRecognizer()
        _ = settled(r)
        _ = r.process(frame(2, t: 0.05))
        #expect(r.expireDip() == [.ended])
        #expect(r.process(frame(3, t: 0.06)).isEmpty)
        #expect(r.process(frame(3, t: 0.08)).isEmpty)
        #expect(r.process(frame(3, t: 0.10)) == [.began])
    }

    @Test func expireDipDuringSettleDoesNothing() {
        let r = GestureRecognizer()
        _ = r.process(frame(3, t: 0))
        _ = r.process(frame(2, t: 0.02))
        #expect(!r.isInDip)
        #expect(r.expireDip().isEmpty)
    }
}

@Suite struct MultiStepTests {
    private func session(_ config: GestureConfig = .init()) -> GestureRecognizer {
        let r = GestureRecognizer(config: config)
        for _ in 0..<config.settleFrames { _ = r.process(frame(3)) }
        return r
    }

    @Test func fastRightMotionEmitsTwoSteps() {
        let r = session()
        #expect(r.process(frame(3, x: 0.70)) == [.step(.next), .step(.next)])
    }

    // Exact binary fractions: threshold 0.125, a jump of exactly 3 thresholds (0.375).
    @Test func exactlyThreeThresholdsEmitsThreeSteps() {
        let r = session(GestureConfig(stepThreshold: 0.125))
        #expect(r.process(frame(3, x: 0.875)) == Array(repeating: .step(.next), count: 3))
    }

    @Test func motionIsCappedAtMax() {
        let r = session(GestureConfig(stepThreshold: 0.125, maxStepsPerFrame: 2))
        #expect(r.process(frame(3, x: 0.875)) == Array(repeating: .step(.next), count: 2))
    }

    @Test func maxStepsOneRestoresSingleStep() {
        let r = session(GestureConfig(maxStepsPerFrame: 1))
        #expect(r.process(frame(3, x: 0.70)) == [.step(.next)])
    }

    @Test func leftMotionEmitsMultiplePrevious() {
        let r = session()
        #expect(r.process(frame(3, x: 0.30)) == [.step(.previous), .step(.previous)])
    }

    @Test func verticalMotionEmitsMultipleSteps() {
        let r = session()
        #expect(r.process(frame(3, y: 0.75)) == [.step(.up), .step(.up)])
        let d = session(GestureConfig(verticalStepThreshold: 0.125))
        #expect(d.process(frame(3, y: 0.125)) == Array(repeating: .step(.down), count: 3))
        let one = session(GestureConfig(maxStepsPerFrame: 1))
        #expect(one.process(frame(3, y: 0.75)) == [.step(.up)])
    }

    @Test func anchorResetsAfterMultiStep() {
        let r = session()
        #expect(r.process(frame(3, x: 0.70)).count == 2)
        #expect(r.process(frame(3, x: 0.75)).isEmpty)
        #expect(r.process(frame(3, x: 0.79)) == [.step(.next)])
    }

    @Test func largeReversalEmitsMultipleReverseSteps() {
        let r = session()
        #expect(r.process(frame(3, x: 0.60)) == [.step(.next)])
        // Retreat of 0.20 from the peak at 0.60, threshold 0.08, factor 1.25.
        #expect(r.process(frame(3, x: 0.40)) == [.step(.previous), .step(.previous)])
    }

    @Test func reversalBranchWithBlockedForwardPathEmitsMultipleSteps() {
        // The vertical drift blocks the forward path (|dx| <= |dy|), so only the reversal rule can fire.
        let r = session()
        #expect(r.process(frame(3, x: 0.60)) == [.step(.next)])
        #expect(r.process(frame(3, x: 0.67)).isEmpty)
        // Retreat 0.20: 1 + floor((0.20 - 0.10) / 0.08) = 2.
        #expect(r.process(frame(3, x: 0.47, y: 0.65)) == [.step(.previous), .step(.previous)])
    }

    @Test func reversalCountIgnoresTravelInTheOldDirection() {
        // Peak 0.67 is 0.07 past the step point 0.60. Returning to 0.51 is only 0.09 past it, so one step.
        let r = session()
        #expect(r.process(frame(3, x: 0.60)) == [.step(.next)])
        #expect(r.process(frame(3, x: 0.67)).isEmpty)
        #expect(r.process(frame(3, x: 0.51, y: 0.65)) == [.step(.previous)])
    }

    @Test func reversalCountAddsOneStepPerExtraThreshold() {
        // Exact floats: threshold 0.25, factor 1.5, retreat 0.9375 - 0.3125 = 0.625 = 1.5T + T -> 2 steps.
        let r = session(GestureConfig(stepThreshold: 0.25, verticalStepThreshold: 0.25, reversalFactor: 1.5))
        #expect(r.process(frame(3, x: 0.75)) == [.step(.next)])
        #expect(r.process(frame(3, x: 0.9375)).isEmpty)
        #expect(r.process(frame(3, x: 0.3125, y: 1.0)) == [.step(.previous), .step(.previous)])
    }

    @Test func reversalAtExactlyFactorTimesThresholdEmitsOne() {
        // All values are exact binary fractions: retreat 0.9375 - 0.5625 = 0.375 = 1.5 * 0.25.
        let r = session(GestureConfig(stepThreshold: 0.25, reversalFactor: 1.5))
        #expect(r.process(frame(3, x: 0.75)) == [.step(.next)])
        #expect(r.process(frame(3, x: 0.9375)).isEmpty)
        #expect(r.process(frame(3, x: 0.5625)) == [.step(.previous)])
    }

    @Test func retreatJustBelowFactorEmitsNothing() {
        let r = session(GestureConfig(stepThreshold: 0.25, reversalFactor: 1.5))
        #expect(r.process(frame(3, x: 0.75)) == [.step(.next)])
        #expect(r.process(frame(3, x: 0.9375)).isEmpty)
        #expect(r.process(frame(3, x: 0.5625 + 0.01)).isEmpty)
    }

    @Test func invertDirectionSwapsAllEvents() {
        let r = session(GestureConfig(invertDirection: true))
        #expect(r.process(frame(3, x: 0.70)) == [.step(.previous), .step(.previous)])
        #expect(r.process(frame(3, x: 0.50)) == [.step(.next), .step(.next)])
    }

    @Test func invertVerticalSwapsAllEvents() {
        let r = session(GestureConfig(invertVertical: true))
        #expect(r.process(frame(3, y: 0.75)) == [.step(.down), .step(.down)])
    }

    @Test func multiStepNeverCountsAsTap() {
        let r = session()
        _ = r.process(frame(3, x: 0.70, t: 0.1))
        #expect(r.process(frame(0, t: 0.15)) == [.ended])
    }
}

private func frameIds(_ ids: [Int], x: Float = 0.5, y: Float = 0.5, t: TimeInterval = 0) -> TouchFrame {
    TouchFrame(timestamp: t, points: ids.map { TouchPoint(id: $0, x: x, y: y) })
}

@Suite struct JumpGuardTests {
    private func session(_ config: GestureConfig = .init()) -> GestureRecognizer {
        let r = GestureRecognizer(config: config)
        for _ in 0..<config.settleFrames { _ = r.process(frameIds([0, 1, 2])) }
        return r
    }

    @Test func idSwapWithLargeJumpReanchorsWithoutStep() {
        let r = session()
        #expect(r.process(frameIds([0, 1, 5], x: 0.7)).isEmpty)
        #expect(r.jumpGuardCount == 1)
        // Direction logic works from the new anchor.
        #expect(r.process(frameIds([0, 1, 5], x: 0.79)) == [.step(.next)])
    }

    @Test func idSwapWithoutJumpAlsoReanchors() {
        let r = session()
        #expect(r.process(frameIds([0, 1, 5], x: 0.52)).isEmpty)
        #expect(r.jumpGuardCount == 1)
    }

    @Test func jumpOfExactlyThreeThresholdsIsAllowed() {
        let r = session(GestureConfig(stepThreshold: 0.125))
        #expect(r.process(frameIds([0, 1, 2], x: 0.875)).count == 3)
        #expect(r.jumpGuardCount == 0)
    }

    @Test func jumpJustOverThreeThresholdsReanchors() {
        let r = session(GestureConfig(stepThreshold: 0.125))
        #expect(r.process(frameIds([0, 1, 2], x: 0.876)).isEmpty)
        #expect(r.jumpGuardCount == 1)
    }

    @Test func verticalJumpOverThreeThresholdsReanchors() {
        let r = session(GestureConfig(verticalStepThreshold: 0.125))
        #expect(r.process(frameIds([0, 1, 2], y: 0.876)).isEmpty)
        #expect(r.jumpGuardCount == 1)
        #expect(r.process(frameIds([0, 1, 2], y: 0.876 + 0.13)) == [.step(.up)])
    }

    @Test func legitimateFastMoveWithSameIdsStillEmitsTwoSteps() {
        let r = session()
        #expect(r.process(frameIds([0, 1, 2], x: 0.70)) == [.step(.next), .step(.next)])
        #expect(r.jumpGuardCount == 0)
    }

    @Test func guardClearsStepDirectionState() {
        let r = session()
        #expect(r.process(frameIds([0, 1, 2], x: 0.6)) == [.step(.next)])
        // After the re-anchor a retreat measured from the old peak must not fire a reversal.
        #expect(r.process(frameIds([0, 1, 7], x: 0.9)).isEmpty)
        #expect(r.process(frameIds([0, 1, 7], x: 0.85)).isEmpty)
    }

    @Test func episodeWithReanchorNeverTaps() {
        let r = session()
        _ = r.process(frameIds([0, 1, 5], x: 0.5, t: 0.05))
        #expect(r.jumpGuardCount == 1)
        #expect(r.process(frameIds([], t: 0.1)) == [.ended])
    }

    @Test func beganFrameDoesNotCountAsJump() {
        let r = GestureRecognizer()
        _ = r.process(frameIds([0, 1, 2]))
        _ = r.process(frameIds([0, 1, 2]))
        #expect(r.process(frameIds([0, 1, 9], x: 0.9)) == [.began])
        #expect(r.jumpGuardCount == 0)
    }

    @Test func previousFrameIsForgottenAcrossADip() {
        let r = session()
        _ = r.process(frameIds([0, 1], t: 0.01))
        // Fingers return with a different id set after a dip: handled by the dip-resume path, not the guard.
        #expect(r.process(frameIds([0, 1, 8], x: 0.9, t: 0.02)).isEmpty)
        #expect(r.jumpGuardCount == 0)
    }
}

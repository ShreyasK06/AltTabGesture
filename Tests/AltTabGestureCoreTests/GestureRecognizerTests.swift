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
        // Lift at t: 1 so the touch is too slow to count as a tap.
        #expect(r.process(frame(2, t: 1)) == [.ended])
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
        // Lift at t: 1 so the touch is too slow to count as a tap.
        #expect(r.process(frame(2, t: 1)) == [.ended])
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
        #expect(r.process(frame(3, x: 0.7, y: 0.63)) == [.step(.next)])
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
        return r.process(frame(endCount, t: start + duration))
    }

    @Test func tapEndsWithTapThenEndedTwoFingers() {
        #expect(tapSession(GestureRecognizer()) == [.tap, .ended])
    }

    @Test func tapEndsWithTapThenEndedZeroFingers() {
        #expect(tapSession(GestureRecognizer(), endCount: 0) == [.tap, .ended])
    }

    @Test func slowTouchIsNotATap() {
        #expect(tapSession(GestureRecognizer(), duration: 0.31) == [.ended])
    }

    @Test func durationExactlyAtLimitIsATap() {
        #expect(tapSession(GestureRecognizer(), duration: 0.30) == [.tap, .ended])
    }

    @Test func travelBeyondLimitIsNotATap() {
        #expect(tapSession(GestureRecognizer(), drift: 0.04) == [.ended])
    }

    @Test func travelExactlyAtLimitIsATap() {
        let r = GestureRecognizer(config: GestureConfig(stepThreshold: 10, verticalStepThreshold: 10, tapMaxTravel: 0.25))
        for _ in 0..<3 { _ = r.process(frame(3, x: 0.5, t: 0)) }
        _ = r.process(frame(3, x: 0.75, t: 0.1))
        #expect(r.process(frame(2, t: 0.2)) == [.tap, .ended])
    }

    @Test func verticalTravelBeyondLimitIsNotATap() {
        let r = GestureRecognizer()
        _ = settled(r)
        _ = r.process(frame(3, y: 0.54, t: 0.1))
        #expect(r.process(frame(2, t: 0.2)) == [.ended])
    }

    @Test func sessionWithStepIsNotATap() {
        let r = GestureRecognizer()
        _ = settled(r)
        #expect(r.process(frame(3, x: 0.59, t: 0.1)) == [.step(.next)])
        #expect(r.process(frame(2, x: 0.59, t: 0.15)) == [.ended])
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
        #expect(r.process(frame(2, t: 0.1)) == [.ended])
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
        #expect(tapSession(r, start: 0, duration: 0.1) == [.tap, .ended])
        #expect(tapSession(r, start: 0.3, duration: 0.1) == [.ended])
    }

    @Test func tapAfterIgnoreWindowIsATap() {
        let r = GestureRecognizer()
        #expect(tapSession(r, start: 0, duration: 0.1) == [.tap, .ended])
        #expect(tapSession(r, start: 0.6, duration: 0.1) == [.tap, .ended])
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
        return r.process(frame(2, t: 0.15))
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
        #expect(tapSession(r, start: 0.65, duration: 0.1) == [.tap, .ended])
    }

    @Test func negativeDurationIsNotATap() {
        let r = GestureRecognizer()
        for _ in 0..<3 { _ = r.process(frame(3, t: 5)) }
        #expect(r.process(frame(2, t: 1)) == [.ended])
    }

    @Test func backwardsTimestampMidSessionIsNotATap() {
        let r = GestureRecognizer()
        for _ in 0..<3 { _ = r.process(frame(3, t: 1.0)) }
        _ = r.process(frame(3, t: 1.1))
        _ = r.process(frame(3, t: 1.05))
        #expect(r.process(frame(2, t: 1.2)) == [.ended])
    }

    @Test func durationMeasuredFromFirstSettleFrame() {
        func run(lift: TimeInterval) -> [GestureEvent] {
            let r = GestureRecognizer()
            _ = r.process(frame(3, t: 0))
            _ = r.process(frame(3, t: 0.1))
            _ = r.process(frame(3, t: 0.2))
            return r.process(frame(2, t: lift))
        }
        #expect(run(lift: 0.30) == [.tap, .ended])
        #expect(run(lift: 0.31) == [.ended])
    }

    @Test func settleStartBoundaryExactFloats() {
        let r = GestureRecognizer(config: GestureConfig(tapMaxDuration: 0.5))
        _ = r.process(frame(3, t: 1.0))
        _ = r.process(frame(3, t: 1.25))
        _ = r.process(frame(3, t: 1.375))
        #expect(r.process(frame(2, t: 1.5)) == [.tap, .ended])
        let r2 = GestureRecognizer(config: GestureConfig(tapMaxDuration: 0.5))
        _ = r2.process(frame(3, t: 1.0))
        _ = r2.process(frame(3, t: 1.25))
        _ = r2.process(frame(3, t: 1.375))
        #expect(r2.process(frame(2, t: 1.625)) == [.ended])
    }
}

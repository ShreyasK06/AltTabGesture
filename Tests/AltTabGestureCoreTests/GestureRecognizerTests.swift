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
        #expect(r.process(frame(2)) == [.ended])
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
    }

    @Test func verticalDominantMovementIgnored() {
        let r = GestureRecognizer()
        _ = settled(r)
        #expect(r.process(frame(3, x: 0.6, y: 0.8)).isEmpty)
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
}

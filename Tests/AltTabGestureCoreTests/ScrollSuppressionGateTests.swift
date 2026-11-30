import Testing
@testable import AltTabGestureCore

@Suite struct ScrollSuppressionGateTests {
    @Test func initialStateDoesNotSuppress() {
        #expect(!ScrollSuppressionGate().shouldSuppress(now: 0))
    }

    @Test func zeroToTwoFingersNeverSuppress() {
        let g = ScrollSuppressionGate()
        for (i, n) in [0, 1, 2, 1, 0].enumerated() {
            g.noteTouchCount(n, now: Double(i) * 0.01)
            #expect(!g.shouldSuppress(now: Double(i) * 0.01))
        }
    }

    @Test func threeFingersSuppressImmediately() {
        let g = ScrollSuppressionGate()
        g.noteTouchCount(3, now: 1)
        #expect(g.shouldSuppress(now: 1))
    }

    @Test func fourFingersSuppress() {
        let g = ScrollSuppressionGate()
        g.noteTouchCount(4, now: 1)
        #expect(g.shouldSuppress(now: 1))
    }

    @Test func holdsAfterThreeToOneThenStops() {
        let g = ScrollSuppressionGate()
        g.noteTouchCount(3, now: 1)
        g.noteTouchCount(1, now: 1.1)
        #expect(g.shouldSuppress(now: 1.49))
        #expect(!g.shouldSuppress(now: 1.51))
    }

    @Test func resetStopsImmediately() {
        let g = ScrollSuppressionGate()
        g.noteTouchCount(3, now: 1)
        g.reset()
        #expect(!g.shouldSuppress(now: 1))
    }
}

@Suite struct ScrollSuppressionGateBoundaryTests {
    @Test func holdAfterBoundaryIsExclusive() {
        let g = ScrollSuppressionGate(holdAfter: 0.5)
        g.noteTouchCount(3, now: 1)
        g.noteTouchCount(0, now: 1)
        #expect(g.shouldSuppress(now: 1.25))
        #expect(g.shouldSuppress(now: 1.4999))
        #expect(!g.shouldSuppress(now: 1.5))
    }
}

import Testing
@testable import AltTabGestureCore

private let began = 0x1, changed = 0x4, ended = 0x8, cancelled = 0x10, mayBegin = 0x20

@Suite struct ScrollSwallowTrackerTests {
    @Test func gateActiveSwallows() {
        let t = ScrollSwallowTracker()
        #expect(t.shouldSwallow(gateActive: true, scrollPhase: changed, momentumPhase: 0, now: 1))
    }

    @Test func idleBeginPasses() {
        let t = ScrollSwallowTracker()
        #expect(!t.shouldSwallow(gateActive: false, scrollPhase: began, momentumPhase: 0, now: 1))
        #expect(!t.shouldSwallow(gateActive: false, scrollPhase: changed, momentumPhase: 0, now: 1.01))
    }

    @Test func idleEndedAndCancelledPass() {
        let t = ScrollSwallowTracker()
        #expect(!t.shouldSwallow(gateActive: false, scrollPhase: ended, momentumPhase: 0, now: 1))
        #expect(!t.shouldSwallow(gateActive: false, scrollPhase: cancelled, momentumPhase: 0, now: 1))
        #expect(!t.shouldSwallow(gateActive: false, scrollPhase: 0, momentumPhase: ended, now: 1))
    }

    @Test func momentumAfterLiftSwallowedUntilMomentumEnds() {
        let t = ScrollSwallowTracker()
        #expect(t.shouldSwallow(gateActive: true, scrollPhase: changed, momentumPhase: 0, now: 1))
        // Fingers lifted, gate released.
        #expect(t.shouldSwallow(gateActive: false, scrollPhase: changed, momentumPhase: 0, now: 1.6))
        #expect(!t.shouldSwallow(gateActive: false, scrollPhase: ended, momentumPhase: 0, now: 1.61))
        #expect(t.shouldSwallow(gateActive: false, scrollPhase: 0, momentumPhase: 0x1, now: 1.7))
        #expect(t.shouldSwallow(gateActive: false, scrollPhase: 0, momentumPhase: 0x2, now: 2.0))
        #expect(!t.shouldSwallow(gateActive: false, scrollPhase: 0, momentumPhase: ended, now: 2.5))
        // Sequence over: later events pass.
        #expect(!t.shouldSwallow(gateActive: false, scrollPhase: changed, momentumPhase: 0, now: 2.6))
    }

    @Test func newBeganAfterLiftPassesAndEndsSwallowing() {
        let t = ScrollSwallowTracker()
        _ = t.shouldSwallow(gateActive: true, scrollPhase: changed, momentumPhase: 0, now: 1)
        #expect(!t.shouldSwallow(gateActive: false, scrollPhase: began, momentumPhase: 0, now: 1.8))
        #expect(!t.shouldSwallow(gateActive: false, scrollPhase: changed, momentumPhase: 0, now: 1.81))
    }

    @Test func mayBeginAfterLiftPasses() {
        let t = ScrollSwallowTracker()
        _ = t.shouldSwallow(gateActive: true, scrollPhase: changed, momentumPhase: 0, now: 1)
        #expect(!t.shouldSwallow(gateActive: false, scrollPhase: mayBegin, momentumPhase: 0, now: 1.8))
    }

    @Test func ceilingPassesAfterMaxTail() {
        let t = ScrollSwallowTracker(maxTail: 3.0)
        _ = t.shouldSwallow(gateActive: true, scrollPhase: changed, momentumPhase: 0, now: 1)
        #expect(t.shouldSwallow(gateActive: false, scrollPhase: 0, momentumPhase: 0x2, now: 3.9))
        #expect(!t.shouldSwallow(gateActive: false, scrollPhase: 0, momentumPhase: 0x2, now: 4.0))
        // Swallowing is over for good.
        #expect(!t.shouldSwallow(gateActive: false, scrollPhase: 0, momentumPhase: 0x2, now: 4.1))
    }

    @Test func swallowedSequenceEndDoesNotRestartSwallowing() {
        let t = ScrollSwallowTracker()
        _ = t.shouldSwallow(gateActive: true, scrollPhase: changed, momentumPhase: 0, now: 1)
        #expect(!t.shouldSwallow(gateActive: false, scrollPhase: 0, momentumPhase: cancelled, now: 1.5))
        #expect(!t.shouldSwallow(gateActive: false, scrollPhase: 0, momentumPhase: 0x2, now: 1.6))
    }

    @Test func resetClearsEverything() {
        let t = ScrollSwallowTracker()
        _ = t.shouldSwallow(gateActive: true, scrollPhase: changed, momentumPhase: 0, now: 1)
        t.reset()
        #expect(!t.shouldSwallow(gateActive: false, scrollPhase: changed, momentumPhase: 0, now: 1.1))
    }

    @Test func twoFingerStartedSequenceKeepsSwallowedThroughMomentum() {
        let t = ScrollSwallowTracker()
        // Began with two fingers: gate inactive, passes.
        #expect(!t.shouldSwallow(gateActive: false, scrollPhase: began, momentumPhase: 0, now: 1))
        #expect(!t.shouldSwallow(gateActive: false, scrollPhase: changed, momentumPhase: 0, now: 1.05))
        // Third finger lands.
        #expect(t.shouldSwallow(gateActive: true, scrollPhase: changed, momentumPhase: 0, now: 1.1))
        // Lift, gate hold elapsed, momentum continues.
        #expect(t.shouldSwallow(gateActive: false, scrollPhase: 0, momentumPhase: 0x1, now: 1.8))
        #expect(t.shouldSwallow(gateActive: false, scrollPhase: 0, momentumPhase: 0x2, now: 2.5))
        #expect(!t.shouldSwallow(gateActive: false, scrollPhase: 0, momentumPhase: ended, now: 3.0))
    }
}

import Testing
@testable import AltTabGestureCore

// CGScrollPhase / CGMomentumScrollPhase values from CGEventTypes.h.
private let began = 1, changed = 2, ended = 4, cancelled = 8, mayBegin = 128
private let momBegin = 1, momContinue = 2, momEnd = 3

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
        #expect(!t.shouldSwallow(gateActive: false, scrollPhase: 0, momentumPhase: momEnd, now: 1))
    }

    @Test func momentumAfterLiftSwallowedUntilMomentumEnds() {
        let t = ScrollSwallowTracker()
        #expect(t.shouldSwallow(gateActive: true, scrollPhase: changed, momentumPhase: 0, now: 1))
        // Fingers lifted, gate released.
        #expect(t.shouldSwallow(gateActive: false, scrollPhase: changed, momentumPhase: 0, now: 1.6))
        #expect(!t.shouldSwallow(gateActive: false, scrollPhase: ended, momentumPhase: 0, now: 1.61))
        #expect(t.shouldSwallow(gateActive: false, scrollPhase: 0, momentumPhase: momBegin, now: 1.7))
        #expect(t.shouldSwallow(gateActive: false, scrollPhase: 0, momentumPhase: momContinue, now: 2.0))
        #expect(!t.shouldSwallow(gateActive: false, scrollPhase: 0, momentumPhase: momEnd, now: 2.5))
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
        #expect(t.shouldSwallow(gateActive: false, scrollPhase: 0, momentumPhase: momContinue, now: 3.9))
        #expect(!t.shouldSwallow(gateActive: false, scrollPhase: 0, momentumPhase: momContinue, now: 4.0))
        // Swallowing is over for good.
        #expect(!t.shouldSwallow(gateActive: false, scrollPhase: 0, momentumPhase: momContinue, now: 4.1))
    }

    @Test func swallowedSequenceEndDoesNotRestartSwallowing() {
        let t = ScrollSwallowTracker()
        _ = t.shouldSwallow(gateActive: true, scrollPhase: changed, momentumPhase: 0, now: 1)
        #expect(!t.shouldSwallow(gateActive: false, scrollPhase: 0, momentumPhase: momEnd, now: 1.5))
        #expect(!t.shouldSwallow(gateActive: false, scrollPhase: 0, momentumPhase: momContinue, now: 1.6))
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
        #expect(t.shouldSwallow(gateActive: false, scrollPhase: 0, momentumPhase: momBegin, now: 1.8))
        #expect(t.shouldSwallow(gateActive: false, scrollPhase: 0, momentumPhase: momContinue, now: 2.5))
        #expect(!t.shouldSwallow(gateActive: false, scrollPhase: 0, momentumPhase: momEnd, now: 3.0))
    }

    @Test func scrollEndedWhileGateActivePassesWithoutChangingState() {
        let t = ScrollSwallowTracker()
        #expect(!t.shouldSwallow(gateActive: true, scrollPhase: ended, momentumPhase: 0, now: 1))
        // Was not swallowing: later continuation with gate off passes.
        #expect(!t.shouldSwallow(gateActive: false, scrollPhase: changed, momentumPhase: 0, now: 1.1))
        #expect(!t.shouldSwallow(gateActive: true, scrollPhase: cancelled, momentumPhase: 0, now: 1.2))
    }

    @Test func scrollEndedWhileGateActiveDoesNotExtendSwallowing() {
        let t = ScrollSwallowTracker(maxTail: 3.0)
        _ = t.shouldSwallow(gateActive: true, scrollPhase: changed, momentumPhase: 0, now: 1)
        #expect(!t.shouldSwallow(gateActive: true, scrollPhase: ended, momentumPhase: 0, now: 2.5))
        // Ceiling still measured from the last swallowed event at t=1.
        #expect(!t.shouldSwallow(gateActive: false, scrollPhase: 0, momentumPhase: momContinue, now: 4.0))
    }

    @Test func momentumEndPassesAndClearsSwallowing() {
        let t = ScrollSwallowTracker()
        _ = t.shouldSwallow(gateActive: true, scrollPhase: changed, momentumPhase: 0, now: 1)
        #expect(!t.shouldSwallow(gateActive: false, scrollPhase: 0, momentumPhase: momEnd, now: 1.6))
        #expect(!t.shouldSwallow(gateActive: false, scrollPhase: changed, momentumPhase: 0, now: 1.7))
    }

    @Test func mayBeginWithGateOffClearsSwallowing() {
        let t = ScrollSwallowTracker()
        _ = t.shouldSwallow(gateActive: true, scrollPhase: changed, momentumPhase: 0, now: 1)
        #expect(!t.shouldSwallow(gateActive: false, scrollPhase: mayBegin, momentumPhase: 0, now: 1.8))
        #expect(!t.shouldSwallow(gateActive: false, scrollPhase: 0, momentumPhase: momContinue, now: 1.9))
    }

    @Test func mouseWheelPassesWhileSwallowing() {
        let t = ScrollSwallowTracker()
        _ = t.shouldSwallow(gateActive: true, scrollPhase: changed, momentumPhase: 0, now: 1)
        #expect(!t.shouldSwallow(gateActive: false, scrollPhase: 0, momentumPhase: 0, now: 1.6))
    }

    @Test func realisticSequence() {
        let t = ScrollSwallowTracker()
        func e(_ gate: Bool, _ sp: Int, _ mp: Int, _ now: Double) -> Bool {
            t.shouldSwallow(gateActive: gate, scrollPhase: sp, momentumPhase: mp, now: now)
        }
        #expect(e(false, began, 0, 1.00) == false)
        #expect(e(false, changed, 0, 1.02) == false)
        #expect(e(true, changed, 0, 1.10) == true)
        #expect(e(true, changed, 0, 1.12) == true)
        #expect(e(true, ended, 0, 1.15) == false)
        #expect(e(false, 0, momBegin, 1.20) == true)
        #expect(e(false, 0, momContinue, 1.80) == true)
        #expect(e(false, 0, momContinue, 2.40) == true)
        #expect(e(false, 0, momEnd, 2.90) == false)
        #expect(e(false, began, 0, 3.50) == false)
        #expect(e(false, changed, 0, 3.52) == false)
    }
}

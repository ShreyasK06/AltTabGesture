import Testing
import Foundation
@testable import AltTabGestureCore

final class FakePoster: KeyPoster {
    enum Call: Equatable {
        case modifier(Bool)
        case tab(shift: Bool)
        case arrow(up: Bool)
        case closeWindow
    }
    var calls: [Call] = []
    func setModifier(down: Bool) { calls.append(.modifier(down)) }
    func tapTab(shift: Bool) { calls.append(.tab(shift: shift)) }
    func tapArrow(up: Bool) { calls.append(.arrow(up: up)) }
    func tapCloseWindow() { calls.append(.closeWindow) }
}

@Suite struct ShortcutDriverTests {
    private func quiet(_ inactivity: TimeInterval = 10) -> GestureConfig {
        GestureConfig(inactivityTimeout: inactivity, frameSilenceTimeout: 1000)
    }

    @Test func beganThenStepsThenEndedSequence() {
        let p = FakePoster()
        let d = ShortcutDriver(poster: p)
        d.handle(.began, now: 0)
        d.handle(.step(.next), now: 1)
        d.handle(.step(.next), now: 2)
        d.handle(.ended, now: 3)
        #expect(p.calls == [.modifier(true), .tab(shift: false), .tab(shift: false), .modifier(false)])
    }

    @Test func threeStepsInOneBatchPressOptionOnceAndTapThreeTimes() {
        let p = FakePoster()
        let d = ShortcutDriver(poster: p)
        d.handle(.began, now: 0)
        for event in [GestureEvent](repeating: .step(.next), count: 3) { d.handle(event, now: 1) }
        #expect(p.calls == [.modifier(true), .tab(shift: false), .tab(shift: false), .tab(shift: false)])
    }

    @Test func checkTimeoutReportsWhetherItReleasedOption() {
        let p = FakePoster()
        let d = ShortcutDriver(poster: p, config: quiet(10))
        #expect(d.checkTimeout(now: 0) == false)
        d.handle(.began, now: 0)
        d.handle(.step(.next), now: 1)
        #expect(d.checkTimeout(now: 5) == false)
        #expect(d.checkTimeout(now: 20) == true)
        #expect(p.calls.last == .modifier(false))
        #expect(d.checkTimeout(now: 30) == false)
    }

    @Test func checkTimeoutReturnsFalseWhenOnlyArmed() {
        let p = FakePoster()
        let d = ShortcutDriver(poster: p, config: quiet(10))
        d.handle(.began, now: 0)
        #expect(d.checkTimeout(now: 20) == false)
        #expect(p.calls.isEmpty)
    }

    @Test func beganAlonePostsNothing() {
        let p = FakePoster()
        let d = ShortcutDriver(poster: p)
        d.handle(.began, now: 0)
        #expect(p.calls.isEmpty)
    }

    @Test func beganThenEndedPostsNothing() {
        let p = FakePoster()
        let d = ShortcutDriver(poster: p)
        d.handle(.began, now: 0)
        d.handle(.ended, now: 1)
        #expect(p.calls.isEmpty)
    }

    @Test func firstStepPressesThenTabs() {
        let p = FakePoster()
        let d = ShortcutDriver(poster: p)
        d.handle(.began, now: 0)
        d.handle(.step(.next), now: 1)
        #expect(p.calls == [.modifier(true), .tab(shift: false)])
    }

    @Test func verticalStepBeforeHorizontalPostsNothing() {
        let p = FakePoster()
        let d = ShortcutDriver(poster: p)
        d.handle(.began, now: 0)
        d.handle(.step(.up), now: 1)
        d.handle(.step(.down), now: 2)
        #expect(p.calls.isEmpty)
    }

    @Test func verticalStepAfterHorizontalTapsArrowOnly() {
        let p = FakePoster()
        let d = ShortcutDriver(poster: p)
        d.handle(.began, now: 0)
        d.handle(.step(.next), now: 1)
        p.calls.removeAll()
        d.handle(.step(.up), now: 2)
        d.handle(.step(.down), now: 3)
        #expect(p.calls == [.arrow(up: true), .arrow(up: false)])
    }

    @Test func verticalStepRefreshesActivity() {
        let p = FakePoster()
        let d = ShortcutDriver(poster: p, config: GestureConfig(inactivityTimeout: 10, frameSilenceTimeout: 1000))
        d.handle(.began, now: 0)
        d.handle(.step(.next), now: 1)
        d.handle(.step(.up), now: 9)
        d.checkTimeout(now: 15)
        #expect(!p.calls.contains(.modifier(false)))
        d.checkTimeout(now: 20)
        #expect(p.calls.last == .modifier(false))
    }

    @Test func secondStepOnlyTabs() {
        let p = FakePoster()
        let d = ShortcutDriver(poster: p)
        d.handle(.began, now: 0)
        d.handle(.step(.next), now: 1)
        p.calls.removeAll()
        d.handle(.step(.next), now: 2)
        #expect(p.calls == [.tab(shift: false)])
    }

    @Test func endedAfterStepsReleases() {
        let p = FakePoster()
        let d = ShortcutDriver(poster: p)
        d.handle(.began, now: 0)
        d.handle(.step(.next), now: 1)
        p.calls.removeAll()
        d.handle(.ended, now: 2)
        #expect(p.calls == [.modifier(false)])
    }

    @Test func previousUsesShift() {
        let p = FakePoster()
        let d = ShortcutDriver(poster: p)
        d.handle(.began, now: 0)
        d.handle(.step(.previous), now: 1)
        #expect(p.calls == [.modifier(true), .tab(shift: true)])
    }

    @Test func stepWithoutBeganPostsNothing() {
        let p = FakePoster()
        let d = ShortcutDriver(poster: p)
        d.handle(.step(.next), now: 0)
        #expect(p.calls.isEmpty)
    }

    @Test func endedWithoutBeganPostsNothing() {
        let p = FakePoster()
        let d = ShortcutDriver(poster: p)
        d.handle(.ended, now: 0)
        #expect(p.calls.isEmpty)
    }

    @Test func forceReleaseReleasesOnce() {
        let p = FakePoster()
        let d = ShortcutDriver(poster: p)
        d.handle(.began, now: 0)
        d.handle(.step(.next), now: 0.5)
        d.forceRelease()
        d.forceRelease()
        #expect(p.calls == [.modifier(true), .tab(shift: false), .modifier(false)])
    }

    @Test func forceReleaseWhileOnlyArmedPostsNothing() {
        let p = FakePoster()
        let d = ShortcutDriver(poster: p)
        d.handle(.began, now: 0)
        d.forceRelease()
        #expect(p.calls.isEmpty)
        d.handle(.step(.next), now: 1)  // disarmed: nothing
        #expect(p.calls.isEmpty)
    }

    @Test func timeoutReleasesAfterInactivity() {
        let p = FakePoster()
        let d = ShortcutDriver(poster: p, config: quiet())
        d.handle(.began, now: 0)
        d.handle(.step(.next), now: 0)
        d.checkTimeout(now: 10)
        #expect(p.calls == [.modifier(true), .tab(shift: false)])
        d.checkTimeout(now: 10.5)
        #expect(p.calls == [.modifier(true), .tab(shift: false), .modifier(false)])
        d.checkTimeout(now: 100)
        #expect(p.calls.count == 3)
    }

    @Test func timeoutDisarmsArmedState() {
        let p = FakePoster()
        let d = ShortcutDriver(poster: p, config: quiet())
        d.handle(.began, now: 0)
        d.checkTimeout(now: 11)
        d.handle(.step(.next), now: 12)
        #expect(p.calls.isEmpty)
    }

    @Test func activityResetsTimeout() {
        let p = FakePoster()
        let d = ShortcutDriver(poster: p, config: quiet())
        d.handle(.began, now: 0)
        d.handle(.step(.next), now: 8)
        d.checkTimeout(now: 15)
        #expect(p.calls == [.modifier(true), .tab(shift: false)])
        d.checkTimeout(now: 18.5)
        #expect(p.calls.last == .modifier(false))
    }

    @Test func stepAfterEndedIsIgnored() {
        let p = FakePoster()
        let d = ShortcutDriver(poster: p)
        d.handle(.began, now: 0)
        d.handle(.step(.next), now: 1)
        d.handle(.ended, now: 2)
        d.handle(.step(.next), now: 3)
        #expect(p.calls == [.modifier(true), .tab(shift: false), .modifier(false)])
    }

    @Test func beganReengagesAfterRelease() {
        let p = FakePoster()
        let d = ShortcutDriver(poster: p)
        d.handle(.began, now: 0)
        d.handle(.step(.next), now: 1)
        d.handle(.ended, now: 2)
        d.handle(.began, now: 3)
        d.handle(.step(.next), now: 4)
        #expect(p.calls == [.modifier(true), .tab(shift: false), .modifier(false),
                            .modifier(true), .tab(shift: false)])
    }

    // MARK: frame-silence watchdog

    @Test func silenceReleasesAfterTimeout() {
        let p = FakePoster()
        let d = ShortcutDriver(poster: p, config: GestureConfig(frameSilenceTimeout: 2))
        d.handle(.began, now: 0)
        d.handle(.step(.next), now: 0.1)
        d.noteFrame(now: 0.1)
        d.checkTimeout(now: 2.0)
        #expect(p.calls == [.modifier(true), .tab(shift: false)])
        d.checkTimeout(now: 2.2)
        #expect(p.calls.last == .modifier(false))
    }

    @Test func framesKeepItHeld() {
        let p = FakePoster()
        let d = ShortcutDriver(poster: p, config: GestureConfig(frameSilenceTimeout: 2))
        d.handle(.began, now: 0)
        d.handle(.step(.next), now: 0.1)
        for t in stride(from: 1.0, through: 6.0, by: 1.0) {
            d.noteFrame(now: t)
            d.checkTimeout(now: t + 0.5)
        }
        #expect(p.calls == [.modifier(true), .tab(shift: false)])
    }

    @Test func silenceWhileOnlyArmedDisarms() {
        let p = FakePoster()
        let d = ShortcutDriver(poster: p, config: GestureConfig(frameSilenceTimeout: 2))
        d.handle(.began, now: 0)
        d.checkTimeout(now: 3)
        d.handle(.step(.next), now: 3.1)
        #expect(p.calls.isEmpty)
    }

    @Test func tapPostsNothingInAnyState() {
        let p = FakePoster()
        let d = ShortcutDriver(poster: p)
        d.handle(.tap, now: 0)
        d.handle(.began, now: 1)
        d.handle(.tap, now: 1.1)
        d.handle(.step(.next), now: 2)
        let before = p.calls
        d.handle(.tap, now: 2.1)
        #expect(p.calls == before)
        #expect(p.calls == [.modifier(true), .tab(shift: false)])
        d.handle(.ended, now: 3)
        #expect(p.calls.last == .modifier(false))
    }
}

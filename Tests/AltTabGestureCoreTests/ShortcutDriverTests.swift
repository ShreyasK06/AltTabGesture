import Testing
import Foundation
@testable import AltTabGestureCore

final class FakePoster: KeyPoster {
    enum Call: Equatable {
        case modifier(Bool)
        case tab(shift: Bool)
    }
    var calls: [Call] = []
    func setModifier(down: Bool) { calls.append(.modifier(down)) }
    func tapTab(shift: Bool) { calls.append(.tab(shift: shift)) }
}

@Suite struct ShortcutDriverTests {
    @Test func beganThenStepsThenEndedSequence() {
        let p = FakePoster()
        let d = ShortcutDriver(poster: p)
        d.handle(.began, now: 0)
        d.handle(.step(.next), now: 1)
        d.handle(.step(.next), now: 2)
        d.handle(.ended, now: 3)
        #expect(p.calls == [.modifier(true), .tab(shift: false), .tab(shift: false), .modifier(false)])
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
        d.forceRelease()
        d.forceRelease()
        #expect(p.calls == [.modifier(true), .modifier(false)])
    }

    @Test func timeoutReleasesAfterInactivity() {
        let p = FakePoster()
        let d = ShortcutDriver(poster: p, config: GestureConfig(inactivityTimeout: 10))
        d.handle(.began, now: 0)
        d.checkTimeout(now: 10)
        #expect(p.calls == [.modifier(true)])
        d.checkTimeout(now: 10.5)
        #expect(p.calls == [.modifier(true), .modifier(false)])
        d.checkTimeout(now: 100)
        #expect(p.calls.count == 2)
    }

    @Test func activityResetsTimeout() {
        let p = FakePoster()
        let d = ShortcutDriver(poster: p, config: GestureConfig(inactivityTimeout: 10))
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
        d.handle(.ended, now: 1)
        d.handle(.step(.next), now: 2)
        #expect(p.calls == [.modifier(true), .modifier(false)])
    }

    @Test func beganReengagesAfterRelease() {
        let p = FakePoster()
        let d = ShortcutDriver(poster: p)
        d.handle(.began, now: 0)
        d.handle(.ended, now: 1)
        d.handle(.began, now: 2)
        d.handle(.step(.next), now: 3)
        #expect(p.calls == [.modifier(true), .modifier(false), .modifier(true), .tab(shift: false)])
    }
}

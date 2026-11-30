import Testing
@testable import AltTabGestureCore

@Suite struct PermissionGatedKeyPosterTests {
    @Test func untrustedPressAndTapPostNothing() {
        let inner = FakePoster()
        let g = PermissionGatedKeyPoster(inner: inner, isTrusted: { false })
        g.setModifier(down: true)
        g.tapTab(shift: false)
        g.tapTab(shift: true)
        #expect(inner.calls.isEmpty)
    }

    @Test func trustedPassesThrough() {
        let inner = FakePoster()
        let g = PermissionGatedKeyPoster(inner: inner, isTrusted: { true })
        g.setModifier(down: true)
        g.tapTab(shift: true)
        g.setModifier(down: false)
        #expect(inner.calls == [.modifier(true), .tab(shift: true), .modifier(false)])
    }

    @Test func releaseForwardedAfterTrustRevoked() {
        let inner = FakePoster()
        nonisolated(unsafe) var trusted = true
        let g = PermissionGatedKeyPoster(inner: inner, isTrusted: { trusted })
        g.setModifier(down: true)
        trusted = false
        g.setModifier(down: false)
        #expect(inner.calls == [.modifier(true), .modifier(false)])
    }

    @Test func releaseForwardedWhenNeverPressed() {
        let inner = FakePoster()
        let g = PermissionGatedKeyPoster(inner: inner, isTrusted: { false })
        g.setModifier(down: false)
        #expect(inner.calls == [.modifier(false)])
    }

    @Test func arrowBlockedWhenUntrusted() {
        let inner = FakePoster()
        let g = PermissionGatedKeyPoster(inner: inner, isTrusted: { false })
        g.tapArrow(up: true)
        #expect(inner.calls.isEmpty)
    }

    @Test func arrowForwardedWhenTrusted() {
        let inner = FakePoster()
        let g = PermissionGatedKeyPoster(inner: inner, isTrusted: { true })
        g.tapArrow(up: false)
        #expect(inner.calls == [.arrow(up: false)])
    }

    @Test func closeWindowBlockedWhenUntrusted() {
        let inner = FakePoster()
        let g = PermissionGatedKeyPoster(inner: inner, isTrusted: { false })
        g.tapCloseWindow()
        #expect(inner.calls.isEmpty)
    }

    @Test func closeWindowForwardedWhenTrusted() {
        let inner = FakePoster()
        let g = PermissionGatedKeyPoster(inner: inner, isTrusted: { true })
        g.tapCloseWindow()
        #expect(inner.calls == [.closeWindow])
    }

    @Test func releaseStillForwardedAfterCloseWindowBlocked() {
        let inner = FakePoster()
        let g = PermissionGatedKeyPoster(inner: inner, isTrusted: { false })
        g.tapCloseWindow()
        g.setModifier(down: false)
        #expect(inner.calls == [.modifier(false)])
    }
}

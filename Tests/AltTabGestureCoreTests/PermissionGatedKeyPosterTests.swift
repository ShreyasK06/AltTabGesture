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
}

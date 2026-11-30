import Foundation

/// Posts key presses only while trusted. Releases always forward: an unposted
/// release is harmless, a swallowed one leaves the modifier stuck down.
public final class PermissionGatedKeyPoster: KeyPoster {
    private let inner: KeyPoster
    private let isTrusted: () -> Bool

    public init(inner: KeyPoster, isTrusted: @escaping () -> Bool) {
        self.inner = inner
        self.isTrusted = isTrusted
    }

    public func setModifier(down: Bool) {
        if !down || isTrusted() {
            inner.setModifier(down: down)
        }
    }

    public func tapTab(shift: Bool) {
        guard isTrusted() else { return }
        inner.tapTab(shift: shift)
    }

    public func tapArrow(up: Bool) {
        guard isTrusted() else { return }
        inner.tapArrow(up: up)
    }

    public func tapCloseWindow() {
        guard isTrusted() else { return }
        inner.tapCloseWindow()
    }
}

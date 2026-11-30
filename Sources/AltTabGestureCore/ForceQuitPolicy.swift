import Foundation

/// Decides whether a three-finger tap may force quit the frontmost app.
/// Pure logic: the caller supplies the bundle id and the current time.
public struct ForceQuitPolicy: Sendable {
    public static let defaultProtected: Set<String> = [
        "com.local.alttabgesture",
        "com.lwouis.alt-tab-macos",
        "com.apple.finder",
        "com.apple.dock",
        "com.apple.loginwindow",
        "com.apple.systemuiserver",
    ]

    private let protectedBundleIDs: Set<String>
    private let cooldown: TimeInterval
    private var lastQuit: TimeInterval?

    public init(protectedBundleIDs: Set<String> = ForceQuitPolicy.defaultProtected, cooldown: TimeInterval = 1.5) {
        self.protectedBundleIDs = protectedBundleIDs
        self.cooldown = cooldown
    }

    /// Returns true when the app may be force quit; records `now` only in that case.
    public mutating func shouldForceQuit(bundleID: String?, now: TimeInterval) -> Bool {
        guard let bundleID, !protectedBundleIDs.contains(bundleID) else { return false }
        if let lastQuit, now - lastQuit < cooldown { return false }
        lastQuit = now
        return true
    }
}

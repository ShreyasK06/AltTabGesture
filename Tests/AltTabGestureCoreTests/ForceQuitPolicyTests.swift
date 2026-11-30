import Testing
@testable import AltTabGestureCore

@Suite struct ForceQuitPolicyTests {
    @Test func protectedIDsNeverQuit() {
        var p = ForceQuitPolicy()
        for id in ["com.local.alttabgesture", "com.lwouis.alt-tab-macos", "com.apple.finder",
                   "com.apple.dock", "com.apple.loginwindow", "com.apple.systemuiserver"] {
            let r1 = p.shouldForceQuit(bundleID: id, now: 100)
            #expect(!r1)
        }
    }

    @Test func nilNeverQuits() {
        var p = ForceQuitPolicy()
        let r2 = p.shouldForceQuit(bundleID: nil, now: 100)
        #expect(!r2)
    }

    @Test func unknownIDQuits() {
        var p = ForceQuitPolicy()
        let r3 = p.shouldForceQuit(bundleID: "com.example.app", now: 100)
        #expect(r3)
    }

    @Test func cooldownBlocksSecondCallUntilExactlyElapsed() {
        var p = ForceQuitPolicy()
        let r4 = p.shouldForceQuit(bundleID: "com.example.a", now: 10)
        #expect(r4)
        let r5 = p.shouldForceQuit(bundleID: "com.example.b", now: 11.0)
        #expect(!r5)
        let r6 = p.shouldForceQuit(bundleID: "com.example.b", now: 11.49)
        #expect(!r6)
        let r7 = p.shouldForceQuit(bundleID: "com.example.b", now: 11.5)
        #expect(r7)
    }

    @Test func protectedAndNilDoNotStartCooldown() {
        var p = ForceQuitPolicy()
        let r8 = p.shouldForceQuit(bundleID: "com.apple.finder", now: 10)
        #expect(!r8)
        let r9 = p.shouldForceQuit(bundleID: nil, now: 10)
        #expect(!r9)
        let r10 = p.shouldForceQuit(bundleID: "com.example.a", now: 10.1)
        #expect(r10)
    }

    @Test func customProtectedSet() {
        var p = ForceQuitPolicy(protectedBundleIDs: ["x.y"], cooldown: 1)
        let r11 = p.shouldForceQuit(bundleID: "x.y", now: 0)
        #expect(!r11)
        let r12 = p.shouldForceQuit(bundleID: "com.apple.finder", now: 0)
        #expect(r12)
    }
}

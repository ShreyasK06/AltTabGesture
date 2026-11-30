import Testing
@testable import AltTabGestureCore

@Suite struct DeviceArbiterTests {
    @Test func firstDeviceWins() {
        var a = DeviceArbiter()
        let r1 = a.accept(deviceID: 1, touchCount: 3)
        #expect(r1)
        let r2 = a.accept(deviceID: 1, touchCount: 3)
        #expect(r2)
    }

    @Test func secondDeviceDroppedWhileFirstActive() {
        var a = DeviceArbiter()
        _ = a.accept(deviceID: 1, touchCount: 2)
        let r3 = a.accept(deviceID: 2, touchCount: 3)
        #expect(!r3)
        let r4 = a.accept(deviceID: 2, touchCount: 0)
        #expect(!r4)
        let r5 = a.accept(deviceID: 1, touchCount: 3)
        #expect(r5)
    }

    @Test func switchesAfterActiveGoesIdle() {
        var a = DeviceArbiter()
        _ = a.accept(deviceID: 1, touchCount: 3)
        let r6 = a.accept(deviceID: 1, touchCount: 0)
        #expect(r6)  // idle frame still delivered
        let r7 = a.accept(deviceID: 2, touchCount: 1)
        #expect(r7)
        let r8 = a.accept(deviceID: 1, touchCount: 3)
        #expect(!r8)
    }

    @Test func zeroTouchFromIdleDeviceBeforeAnyActiveIsDropped() {
        var a = DeviceArbiter()
        let r9 = a.accept(deviceID: 5, touchCount: 0)
        #expect(!r9)
        let r10 = a.accept(deviceID: 6, touchCount: 1)
        #expect(r10)
    }

    @Test func resetClearsActiveDevice() {
        var a = DeviceArbiter()
        _ = a.accept(deviceID: 1, touchCount: 3)
        a.reset()
        let r11 = a.accept(deviceID: 2, touchCount: 3)
        #expect(r11)
    }
}

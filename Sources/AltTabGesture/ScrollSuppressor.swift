import CoreGraphics
import Foundation
import AltTabGestureCore

/// Swallows scroll-wheel and swipe events while the gate says three or more fingers
/// are (or just were) on the trackpad, so the window behind the switcher does not scroll.
///
/// Fails open: if the tap cannot be created, or the system disables it, events pass through.
/// The callback runs on the main run loop, so it is isolated to the main actor.
@MainActor
final class ScrollSuppressor {
    private let gate: ScrollSuppressionGate
    private var tap: CFMachPort?
    private var source: CFRunLoopSource?

    init(gate: ScrollSuppressionGate) {
        self.gate = gate
    }

    var isRunning: Bool { tap != nil }

    /// Returns false (and leaves everything untouched) if the tap cannot be created.
    func start() -> Bool {
        if tap != nil { return true }
        let scrollWheel: CGEventMask = 1 << 22
        let swipe: CGEventMask = 1 << 31
        let callback: CGEventTapCallBack = { _, type, event, userInfo in
            guard let userInfo else { return Unmanaged.passUnretained(event) }
            let suppressor = Unmanaged<ScrollSuppressor>.fromOpaque(userInfo).takeUnretainedValue()
            // Only Sendable values cross into the main-actor closure; the event stays outside.
            let suppress = MainActor.assumeIsolated { suppressor.shouldSwallow(type: type) }
            return suppress ? nil : Unmanaged.passUnretained(event)
        }
        guard let port = CGEvent.tapCreate(
            tap: .cgSessionEventTap,
            place: .headInsertEventTap,
            options: .defaultTap,
            eventsOfInterest: scrollWheel | swipe,
            callback: callback,
            userInfo: Unmanaged.passUnretained(self).toOpaque()
        ) else { return false }
        let runLoopSource = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, port, 0)
        CFRunLoopAddSource(CFRunLoopGetMain(), runLoopSource, .commonModes)
        CGEvent.tapEnable(tap: port, enable: true)
        tap = port
        source = runLoopSource
        return true
    }

    /// Idempotent.
    func stop() {
        if let tap { CGEvent.tapEnable(tap: tap, enable: false) }
        if let source { CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes) }
        if let tap { CFMachPortInvalidate(tap) }
        tap = nil
        source = nil
    }

    /// True when the event should be discarded. System-disable notifications re-enable the tap and pass through.
    private func shouldSwallow(type: CGEventType) -> Bool {
        switch type {
        case .tapDisabledByTimeout, .tapDisabledByUserInput:
            if let tap { CGEvent.tapEnable(tap: tap, enable: true) }
            return false
        default:
            return gate.shouldSuppress(now: ProcessInfo.processInfo.systemUptime)
        }
    }
}

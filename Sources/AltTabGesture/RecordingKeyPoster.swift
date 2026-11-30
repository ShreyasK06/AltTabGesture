import AltTabGestureCore
import Foundation

/// Logs each key action to the diagnostic recorder, then forwards it unchanged.
final class RecordingKeyPoster: KeyPoster {
    private let inner: KeyPoster
    private let recorder: DiagnosticRecorder
    private let clock: () -> TimeInterval

    init(inner: KeyPoster, recorder: DiagnosticRecorder, clock: @escaping () -> TimeInterval) {
        self.inner = inner
        self.recorder = recorder
        self.clock = clock
    }

    func setModifier(down: Bool) {
        recorder.recordAction(down ? "poster: option down" : "poster: option up", now: clock())
        inner.setModifier(down: down)
    }

    func tapTab(shift: Bool) {
        recorder.recordAction(shift ? "poster: shift-tab" : "poster: tab", now: clock())
        inner.tapTab(shift: shift)
    }

    func tapArrow(up: Bool) {
        recorder.recordAction(up ? "poster: up" : "poster: down", now: clock())
        inner.tapArrow(up: up)
    }

    func tapCloseWindow() {
        recorder.recordAction("poster: close window", now: clock())
        inner.tapCloseWindow()
    }
}

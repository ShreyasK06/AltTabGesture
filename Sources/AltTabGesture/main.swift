import AppKit
import AltTabGestureCore

if CommandLine.arguments.contains("--log-touches") {
    let source = MultitouchTouchSource()
    source.onFrame = { frame in
        let n = frame.points.count
        let meanX = n == 0 ? 0 : frame.points.map(\.x).reduce(0, +) / Float(n)
        print("points=\(n) meanX=\(String(format: "%.3f", meanX))")
    }
    do { try source.start() } catch {
        FileHandle.standardError.write(Data("touch source failed: \(error)\n".utf8))
        exit(1)
    }
    RunLoop.main.run()
} else {
    MainActor.assumeIsolated {
        let app = NSApplication.shared
        let delegate = AppDelegate()  // NSApplication.delegate is weak; keep alive here
        app.delegate = delegate
        app.setActivationPolicy(.accessory)
        app.run()
        withExtendedLifetime(delegate) {}
    }
}

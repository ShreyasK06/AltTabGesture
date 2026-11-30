import Foundation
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
    print("AltTabGesture")
}

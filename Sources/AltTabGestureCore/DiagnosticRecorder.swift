import Foundation

/// Fixed-capacity ring buffer of timestamped diagnostic lines. Appends are O(1) and memory is bounded
/// by `capacity`. It only ever sees finger counts and mean positions, gesture decisions and the keys
/// this app posts; nothing the user types.
public final class DiagnosticRecorder {
    private struct Entry {
        var time: TimeInterval
        var text: String
    }

    public let capacity: Int
    private var entries: [Entry?]
    private var next = 0
    private var total = 0

    public init(capacity: Int = 6000) {
        self.capacity = max(1, capacity)
        entries = Array(repeating: nil, count: max(1, capacity))
    }

    /// Number of entries currently retained.
    public var count: Int { min(total, capacity) }

    public func recordFrame(now: TimeInterval, count: Int, meanX: Float, meanY: Float, deviceTimestamp: TimeInterval) {
        append(now, "frame count=\(count) mean=(\(Self.fixed(Double(meanX))),\(Self.fixed(Double(meanY)))) dev=\(Self.fixed(deviceTimestamp))")
    }

    public func recordEvent(_ event: GestureEvent, now: TimeInterval) {
        let detail: String
        switch event {
        case .began: detail = "began"
        case .ended: detail = "ended"
        case .tap: detail = "tap"
        case .step(.next): detail = "step next"
        case .step(.previous): detail = "step previous"
        case .step(.up): detail = "step up"
        case .step(.down): detail = "step down"
        }
        append(now, "event " + detail)
    }

    public func recordAction(_ action: String, now: TimeInterval) {
        append(now, "action " + action)
    }

    /// The header, a blank line, then the retained entries oldest to newest as `+SS.mmm kind detail`,
    /// with times relative to the oldest retained entry.
    public func snapshot(header: String) -> String {
        var out = header + "\n\n"
        let n = count
        guard n > 0 else { return out + "(no entries)\n" }
        let dropped = total - n
        if dropped > 0 { out += "(\(dropped) older entries dropped)\n" }
        let start = total > capacity ? next : 0
        var origin: TimeInterval = 0
        for i in 0..<n {
            guard let e = entries[(start + i) % capacity] else { continue }
            if i == 0 { origin = e.time }
            let ms = Int(((e.time - origin) * 1000).rounded())
            let sign = ms < 0 ? "-" : "+"
            let a = abs(ms)
            out += sign + Self.pad(a / 1000, 2) + "." + Self.pad(a % 1000, 3) + " " + e.text + "\n"
        }
        return out
    }

    private func append(_ time: TimeInterval, _ text: String) {
        entries[next] = Entry(time: time, text: text)
        next = (next + 1) % capacity
        total += 1
    }

    private static func pad(_ v: Int, _ width: Int) -> String {
        let s = String(v)
        return s.count >= width ? s : String(repeating: "0", count: width - s.count) + s
    }

    private static func fixed(_ v: Double) -> String {
        guard v.isFinite else { return "nan" }
        let ms = Int((v * 1000).rounded())
        return (ms < 0 ? "-" : "") + String(abs(ms) / 1000) + "." + pad(abs(ms) % 1000, 3)
    }
}

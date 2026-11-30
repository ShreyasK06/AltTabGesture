import Testing
import Foundation
@testable import AltTabGestureCore

@Suite struct DiagnosticRecorderTests {
    private func lines(_ r: DiagnosticRecorder) -> [String] {
        var l = r.snapshot(header: "H").split(separator: "\n", omittingEmptySubsequences: false).map(String.init)
        if l.last == "" { l.removeLast() }
        return l
    }

    @Test func emptySnapshotHasHeaderAndNote() {
        let r = DiagnosticRecorder()
        #expect(r.snapshot(header: "Header") == "Header\n\n(no entries)\n")
    }

    @Test func headerThenBlankLineThenEntries() {
        let r = DiagnosticRecorder()
        r.recordAction("poster: tab", now: 100)
        let l = lines(r)
        #expect(l[0] == "H")
        #expect(l[1] == "")
        #expect(l[2] == "+00.000 action poster: tab")
    }

    @Test func timesAreRelativeToFirstEntry() {
        let r = DiagnosticRecorder()
        r.recordAction("a", now: 1000.25)
        r.recordAction("b", now: 1001.5)
        r.recordAction("c", now: 1075.0041)
        let l = lines(r)
        #expect(l[2] == "+00.000 action a")
        #expect(l[3] == "+01.250 action b")
        #expect(l[4] == "+74.754 action c")
    }

    @Test func frameFormat() {
        let r = DiagnosticRecorder()
        r.recordFrame(now: 5, count: 3, meanX: 0.5, meanY: 0.12345, deviceTimestamp: 12.5)
        #expect(lines(r)[2] == "+00.000 frame count=3 mean=(0.500,0.123) dev=12.500")
    }

    @Test func eventFormat() {
        let r = DiagnosticRecorder()
        let events: [GestureEvent] = [.began, .step(.next), .step(.previous), .step(.up), .step(.down), .tap, .ended]
        for e in events { r.recordEvent(e, now: 1) }
        let l = lines(r)
        #expect(Array(l[2...]) == [
            "+00.000 event began", "+00.000 event step next", "+00.000 event step previous",
            "+00.000 event step up", "+00.000 event step down", "+00.000 event tap", "+00.000 event ended",
        ])
    }

    @Test func exactlyCapacityKeepsAllWithoutNote() {
        let r = DiagnosticRecorder(capacity: 4)
        for i in 0..<4 { r.recordAction("e\(i)", now: Double(i)) }
        let l = lines(r)
        #expect(r.count == 4)
        #expect(Array(l[2...]) == ["+00.000 action e0", "+01.000 action e1", "+02.000 action e2", "+03.000 action e3"])
        #expect(!r.snapshot(header: "H").contains("dropped"))
    }

    @Test func capacityPlusOneDropsOldestAndNotes() {
        let r = DiagnosticRecorder(capacity: 4)
        for i in 0..<5 { r.recordAction("e\(i)", now: Double(i)) }
        let l = lines(r)
        #expect(r.count == 4)
        #expect(l[2] == "(1 older entries dropped)")
        // Times are relative to the oldest retained entry.
        #expect(Array(l[3...]) == ["+00.000 action e1", "+01.000 action e2", "+02.000 action e3", "+03.000 action e4"])
    }

    @Test func wraparoundKeepsNewestInOrder() {
        let r = DiagnosticRecorder(capacity: 5)
        for i in 0..<23 { r.recordAction("e\(i)", now: Double(i)) }
        let l = lines(r)
        #expect(r.count == 5)
        #expect(l[2] == "(18 older entries dropped)")
        #expect(l.dropFirst(3).map { String($0.split(separator: " ").last!) } == ["e18", "e19", "e20", "e21", "e22"])
    }

    @Test func neverGrowsPastCapacity() {
        let r = DiagnosticRecorder(capacity: 3)
        for i in 0..<1000 { r.recordAction("x", now: Double(i)) }
        #expect(r.count == 3)
    }

    @Test func capacityIsAtLeastOne() {
        let r = DiagnosticRecorder(capacity: 0)
        r.recordAction("a", now: 0)
        r.recordAction("b", now: 1)
        #expect(r.count == 1)
    }

    @Test func defaultCapacity() {
        #expect(DiagnosticRecorder().capacity == 6000)
    }
}

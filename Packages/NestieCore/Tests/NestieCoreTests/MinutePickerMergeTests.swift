import Foundation
import Testing
@testable import NestieCore

/// Minute-aligned reference (800_000_040 = 13_333_334 * 60).
private let base = Date(timeIntervalSinceReferenceDate: 800_000_040)

@Suite("MinutePickerMerge")
struct MinutePickerMergeTests {
    @Test func untouchedMinuteKeepsOriginalExactly() {
        let original = base + 27.4
        // The picker re-emits the same minute with seconds zeroed.
        #expect(MinutePickerMerge.merge(base, keepingSecondsOf: original) == original)
    }

    @Test func changedMinuteKeepsSeconds() {
        let original = base + 27.4
        let picked = base + 120 // user moved it +2 min
        #expect(MinutePickerMerge.merge(picked, keepingSecondsOf: original) == base + 147.4)
    }

    @Test func changedDateKeepsSeconds() {
        let original = base + 59.999
        let picked = base - 86_400 // previous day, same time
        #expect(MinutePickerMerge.merge(picked, keepingSecondsOf: original) == base - 86_400 + 59.999)
    }

    @Test func pickerValueWithSecondsIsStillMinutePrecision() {
        // If a picker ever passes seconds through, the original's still win.
        let original = base + 10
        let picked = base + 60 + 45
        #expect(MinutePickerMerge.merge(picked, keepingSecondsOf: original) == base + 70)
    }

    @Test func idempotent() {
        let original = base + 33
        let once = MinutePickerMerge.merge(base + 300, keepingSecondsOf: original)
        #expect(MinutePickerMerge.merge(once, keepingSecondsOf: once) == once)
    }

    @Test func durationChangesByExactlyThePickedDelta() {
        let start = base + 12.5
        let end = base + 60 * 4 + 48.25
        let newEnd = MinutePickerMerge.merge(base + 60 * 5, keepingSecondsOf: end)
        #expect(newEnd.timeIntervalSince(start) - end.timeIntervalSince(start) == 60)
    }

    @Test func clampsToLimitWithinSameMinute() {
        let original = base + 50
        let now = base + 20
        #expect(MinutePickerMerge.merge(base, keepingSecondsOf: original, notAfter: now) == now)
    }

    @Test func doesNotClampAFutureMinute() {
        // A genuinely future minute is left for validation to reject.
        let original = base + 50
        let now = base + 20
        let picked = base + 120
        #expect(MinutePickerMerge.merge(picked, keepingSecondsOf: original, notAfter: now) == base + 170)
    }

    @Test func noClampWhenAtOrBeforeLimit() {
        let original = base + 10
        let now = base + 20
        #expect(MinutePickerMerge.merge(base, keepingSecondsOf: original, notAfter: now) == base + 10)
    }

    @Test func handlesDatesBeforeReferenceDate() {
        let negBase = Date(timeIntervalSinceReferenceDate: -600)
        let original = negBase + 15
        #expect(MinutePickerMerge.merge(negBase + 60, keepingSecondsOf: original) == negBase + 75)
    }
}

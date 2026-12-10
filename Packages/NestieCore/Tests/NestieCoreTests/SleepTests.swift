import Foundation
import Testing
@testable import NestieCore

private var utc: Calendar {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "UTC")!
    return calendar
}

/// 2026-12-10 00:00 UTC.
private let midnight = utc.date(from: DateComponents(year: 2026, month: 12, day: 10))!

private func at(hours: Double) -> Date { midnight.addingTimeInterval(hours * 3600) }
private func hours(_ value: Double) -> TimeInterval { TimeInterval(value * 3600) }

@Suite("SleepKind suggestion")
struct SleepKindTests {
    @Test(arguments: [(19.0, SleepKind.night), (23.5, .night), (0.0, .night), (5.9, .night),
                      (6.0, .nap), (12.0, .nap), (18.9, .nap)])
    func byHour(hour: Double, expected: SleepKind) {
        #expect(SleepKind.suggested(at: at(hours: hour), calendar: utc) == expected)
    }
}

@Suite("SleepDayTotals")
struct SleepDayTotalsTests {
    private let today = at(hours: 12)

    @Test func empty() {
        let totals = SleepDayTotals(sleeps: [], on: today, now: today, calendar: utc)
        #expect(totals.total == TimeInterval(0))
        #expect(totals.naps == 0)
        #expect(totals.longestStretch == TimeInterval(0))
    }

    @Test func napsAndTotal() {
        let sleeps = [
            SleepRecord(kind: .nap, startedAt: at(hours: 9), endedAt: at(hours: 10)),
            SleepRecord(kind: .nap, startedAt: at(hours: 13), endedAt: at(hours: 15.5)),
            SleepRecord(kind: .nap, startedAt: at(hours: 30), endedAt: at(hours: 31)),  // tomorrow
        ]
        let totals = SleepDayTotals(sleeps: sleeps, on: today, now: at(hours: 16), calendar: utc)
        #expect(totals.naps == 2)
        #expect(totals.total == hours(3.5))
        #expect(totals.longestStretch == hours(2.5))
    }

    @Test func overnightSplitsAcrossDaysButLongestIsWhole() {
        // 20:00 yesterday to 06:00 today: 10 h whole, 6 h inside today.
        let night = SleepRecord(kind: .night, startedAt: at(hours: -4), endedAt: at(hours: 6))
        let now = at(hours: 8)
        let todayTotals = SleepDayTotals(sleeps: [night], on: today, now: now, calendar: utc)
        #expect(todayTotals.total == hours(6))
        #expect(todayTotals.longestStretch == hours(10))
        #expect(todayTotals.naps == 0)

        let yesterday = SleepDayTotals(sleeps: [night], on: at(hours: -12), now: now, calendar: utc)
        #expect(yesterday.total == hours(4))
        #expect(yesterday.longestStretch == hours(10))
    }

    @Test func runningSleepCountsUpToNow() {
        let running = SleepRecord(kind: .nap, startedAt: at(hours: 13))
        let totals = SleepDayTotals(sleeps: [running], on: today, now: at(hours: 14.25), calendar: utc)
        #expect(totals.total == hours(1.25))
        #expect(totals.naps == 1)
        #expect(totals.longestStretch == hours(1.25))
    }

    @Test func ignoresFutureAndInvertedSleeps() {
        let sleeps = [
            SleepRecord(kind: .nap, startedAt: at(hours: 15), endedAt: at(hours: 16)),   // not started yet
            SleepRecord(kind: .nap, startedAt: at(hours: 10), endedAt: at(hours: 9)),    // inverted
        ]
        let totals = SleepDayTotals(sleeps: sleeps, on: today, now: at(hours: 12), calendar: utc)
        #expect(totals.total == TimeInterval(0))
        #expect(totals.naps == 1)  // inverted nap still started today; it adds no time
        #expect(totals.longestStretch == TimeInterval(0))
    }
}

@Suite("SleepHistory")
struct SleepHistoryTests {
    @Test func lastWakeIsLatestFinishedEnd() {
        let sleeps = [
            SleepRecord(kind: .night, startedAt: at(hours: -4), endedAt: at(hours: 6)),
            SleepRecord(kind: .nap, startedAt: at(hours: 9), endedAt: at(hours: 10)),
        ]
        #expect(SleepHistory.lastWake(sleeps, now: at(hours: 12)) == at(hours: 10))
        #expect(SleepHistory.awakeFor(sleeps, now: at(hours: 12)) == hours(2))
    }

    @Test func noWakeWhileAsleep() {
        let sleeps = [
            SleepRecord(kind: .nap, startedAt: at(hours: 9), endedAt: at(hours: 10)),
            SleepRecord(kind: .nap, startedAt: at(hours: 12)),
        ]
        #expect(SleepHistory.current(sleeps, now: at(hours: 12.5))?.startedAt == at(hours: 12))
        #expect(SleepHistory.lastWake(sleeps, now: at(hours: 12.5)) == nil)
        #expect(SleepHistory.awakeFor(sleeps, now: at(hours: 12.5)) == nil)
    }

    @Test func noHistory() {
        #expect(SleepHistory.lastWake([], now: at(hours: 1)) == nil)
    }

    @Test func ignoresFutureEnds() {
        let sleeps = [SleepRecord(kind: .nap, startedAt: at(hours: 9), endedAt: at(hours: 20))]
        #expect(SleepHistory.lastWake(sleeps, now: at(hours: 12)) == nil)
    }
}

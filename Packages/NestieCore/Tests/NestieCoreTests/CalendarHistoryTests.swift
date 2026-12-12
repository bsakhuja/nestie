import Foundation
import Testing
@testable import NestieCore

private func calendar(firstWeekday: Int) -> Calendar {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "UTC")!
    calendar.locale = Locale(identifier: "en_US")
    calendar.firstWeekday = firstWeekday
    return calendar
}

private let sunday = calendar(firstWeekday: 1)
private let monday = calendar(firstWeekday: 2)

private func date(_ month: Int, _ day: Int, _ hour: Double = 0, year: Int = 2026) -> Date {
    sunday.date(from: DateComponents(year: year, month: month, day: day))!.addingTimeInterval(hour * 3600)
}

private func hours(_ value: Double) -> TimeInterval { TimeInterval(value * 3600) }

@Suite("MonthGrid")
struct MonthGridTests {
    // 1 Dec 2026 is a Tuesday.
    @Test func sundayFirstPadsTwoLeadingCells() {
        let grid = MonthGrid(containing: date(12, 15), calendar: sunday)
        #expect(grid.weeks.count == 5)
        #expect(grid.weeks.allSatisfy { $0.count == 7 })
        #expect(grid.weeks[0].prefix(2).allSatisfy { $0 == nil })
        #expect(grid.weeks[0][2] == date(12, 1))
        #expect(grid.weekdayHeaders.first == "S")
    }

    @Test func mondayFirstPadsOneLeadingCell() {
        let grid = MonthGrid(containing: date(12, 15), calendar: monday)
        #expect(grid.weeks[0][0] == nil)
        #expect(grid.weeks[0][1] == date(12, 1))
        #expect(grid.weekdayHeaders == ["M", "T", "W", "T", "F", "S", "S"])
    }

    @Test func daysAreCompleteAndOrdered() {
        let grid = MonthGrid(containing: date(12, 31, 23), calendar: sunday)
        #expect(grid.days.count == 31)
        #expect(grid.days.first == date(12, 1))
        #expect(grid.days.last == date(12, 31))
        #expect(grid.month == date(12, 1))
        #expect(grid.interval.end == date(1, 1, year: 2027))
    }

    // 1 Feb 2026 is a Sunday and the month has 28 days.
    @Test func februaryFitsFourWeeksWhenSundayFirstAndFiveWhenMondayFirst() {
        #expect(MonthGrid(containing: date(2, 10), calendar: sunday).weeks.count == 4)
        #expect(MonthGrid(containing: date(2, 10), calendar: monday).weeks.count == 5)
    }

    @Test func leapFebruaryHas29Days() {
        let grid = MonthGrid(containing: date(2, 1, year: 2028), calendar: sunday)
        #expect(grid.days.count == 29)
    }

    @Test func shiftsAcrossYears() {
        let december = MonthGrid(containing: date(12, 15), calendar: sunday)
        #expect(december.shifted(byMonths: 1, calendar: sunday).month == date(1, 1, year: 2027))
        #expect(december.shifted(byMonths: -12, calendar: sunday).month == date(12, 1, year: 2025))
    }
}

@Suite("HistoryKind")
struct HistoryKindTests {
    @Test func modesPickTheirTrackers() {
        #expect(HistoryKind.kinds(for: .pregnancy) == [.contraction, .bloodPressure])
        #expect(HistoryKind.kinds(for: .afterBirth) == [.feed, .diaper, .sleep])
        #expect(HistoryKind.kinds(for: .both) == Set(HistoryKind.allCases))
    }
}

private let levelCases: [(Double, MarkerLevel?)] = [
    (0, nil), (1, .low), (3, .low), (4, .medium), (6, .medium), (7, .high), (9, .high),
]

@Suite("MarkerLevel")
struct MarkerLevelTests {
    @Test(arguments: levelCases)
    func thirdsOfRange(value: Double, expected: MarkerLevel?) {
        #expect(MarkerLevel.level(value: value, minimum: 1, maximum: 9) == expected)
    }

    @Test func nothingWithoutAMaximum() {
        #expect(MarkerLevel.level(value: 3, minimum: 0, maximum: 0) == nil)
    }

    @Test func identicalDaysReadAsMedium() {
        #expect(MarkerLevel.level(value: 8, minimum: 8, maximum: 8) == .medium)
    }
}

@Suite("DaySummary")
struct DaySummaryTests {
    @Test func overnightSleepIsClippedByDay() {
        let night = SleepRecord(kind: .night, startedAt: date(12, 10, 20), endedAt: date(12, 11, 6))
        let input = HistoryInput(sleeps: [night])
        let now = date(12, 20)
        let first = DaySummary(day: date(12, 10, 12), input: input, now: now, calendar: sunday)
        let second = DaySummary(day: date(12, 11, 12), input: input, now: now, calendar: sunday)
        #expect(first.sleep.total == hours(4))
        #expect(second.sleep.total == hours(6))
        #expect(second.sleep.longestStretch == hours(10))
    }

    @Test func countsEachTrackerOnItsOwnDay() {
        let input = HistoryInput(
            feeds: [
                FeedRecord(kind: .breast, startedAt: date(12, 10, 8), nursing: 600),
                FeedRecord(kind: .bottle, startedAt: date(12, 10, 23.5), amountML: 90),
                FeedRecord(kind: .bottle, startedAt: date(12, 11, 0.5), amountML: 60),
            ],
            diapers: [DiaperRecord(kind: .both, changedAt: date(12, 10, 9))],
            contractions: [
                ContractionSample(startedAt: date(12, 10, 3), endedAt: date(12, 10, 3.01)),
                ContractionSample(startedAt: date(12, 11, 3)),
            ],
            bloodPressure: [
                BPRecord(systolic: 118, diastolic: 76, measuredAt: date(12, 10, 9)),
                BPRecord(systolic: 142, diastolic: 92, measuredAt: date(12, 10, 15)),
            ]
        )
        let day = DaySummary(day: date(12, 10), input: input, now: date(12, 20), calendar: sunday)
        #expect(day.totals.feeds == 2)
        #expect(day.totals.diapers == 1)
        #expect(day.totals.wet == 1)
        #expect(day.totals.dirty == 1)
        #expect(day.contractions == 1)
        #expect(day.bloodPressureReadings == 2)
        #expect(day.highestBloodPressure == .high)
        #expect(!day.isEmpty)
    }

    @Test func emptyDay() {
        let day = DaySummary(day: date(12, 10), input: HistoryInput(), now: date(12, 20), calendar: sunday)
        #expect(day.isEmpty)
        #expect(day.highestBloodPressure == nil)
    }

    @Test func runningSleepCountsUpToNow() {
        let running = SleepRecord(kind: .nap, startedAt: date(12, 10, 13))
        let day = DaySummary(day: date(12, 10), input: HistoryInput(sleeps: [running]), now: date(12, 10, 14.5), calendar: sunday)
        #expect(day.sleep.total == hours(1.5))
    }

    @Test func sleepOverlapIncludesCarryOverAndRunning() {
        let dayTwo = DateInterval(start: date(12, 11), end: date(12, 12))
        let now = date(12, 11, 12)
        #expect(SleepRecord(kind: .night, startedAt: date(12, 10, 20), endedAt: date(12, 11, 6)).overlaps(dayTwo, now: now))
        #expect(!SleepRecord(kind: .night, startedAt: date(12, 10, 20), endedAt: date(12, 11)).overlaps(dayTwo, now: now))
        #expect(SleepRecord(kind: .nap, startedAt: date(12, 11, 10)).overlaps(dayTwo, now: now))
        #expect(!SleepRecord(kind: .nap, startedAt: date(12, 11, 18), endedAt: date(12, 11, 19)).overlaps(dayTwo, now: now))
    }
}

@Suite("MonthHistory markers")
struct MonthHistoryTests {
    private let now = date(12, 20)

    private func history(_ input: HistoryInput) -> MonthHistory {
        MonthHistory(grid: MonthGrid(containing: date(12, 15), calendar: sunday), input: input, now: now, calendar: sunday)
    }

    @Test func levelsSpreadAcrossTheMonthsRange() {
        // 9 feeds on the 10th, 3 on the 11th, 1 on the 12th.
        var feeds: [FeedRecord] = []
        for (day, count) in [(10, 9), (11, 3), (12, 1)] {
            for index in 0..<count {
                feeds.append(FeedRecord(kind: .bottle, startedAt: date(12, day, Double(index)), amountML: 60))
            }
        }
        let month = history(HistoryInput(feeds: feeds))
        let kinds: Set<HistoryKind> = [.feed]
        #expect(month.markers(for: date(12, 10, 15), kinds: kinds).map(\.level) == [.high])
        #expect(month.markers(for: date(12, 11, 15), kinds: kinds).map(\.level) == [.low])
        #expect(month.markers(for: date(12, 12, 15), kinds: kinds).map(\.level) == [.low])
        #expect(month.markers(for: date(12, 13, 15), kinds: kinds).isEmpty)
    }

    @Test func differencesStayVisibleWhenCountsAreClose() {
        // 8, 9 and 10 feeds: relative to zero these would all be "high".
        var feeds: [FeedRecord] = []
        for (day, count) in [(10, 8), (11, 9), (12, 10)] {
            for index in 0..<count {
                feeds.append(FeedRecord(kind: .bottle, startedAt: date(12, day, Double(index)), amountML: 60))
            }
        }
        let month = history(HistoryInput(feeds: feeds))
        let levels = [10, 11, 12].map { month.markers(for: date(12, $0, 15), kinds: [.feed]).first?.level }
        #expect(levels == [.low, .medium, .high])
    }

    @Test func identicalDaysAreAllMedium() {
        let feeds = [10, 11, 12].map { FeedRecord(kind: .bottle, startedAt: date(12, $0, 8), amountML: 60) }
        let month = history(HistoryInput(feeds: feeds))
        #expect([10, 11, 12].allSatisfy { month.markers(for: date(12, $0), kinds: [.feed]).first?.level == .medium })
    }

    @Test func markersFollowKindsInStableOrder() {
        let input = HistoryInput(
            feeds: [FeedRecord(kind: .bottle, startedAt: date(12, 10, 8), amountML: 60)],
            diapers: [DiaperRecord(kind: .wet, changedAt: date(12, 10, 9))],
            sleeps: [SleepRecord(kind: .nap, startedAt: date(12, 10, 13), endedAt: date(12, 10, 14))]
        )
        let month = history(input)
        #expect(month.markers(for: date(12, 10), kinds: Set(HistoryKind.allCases)).map(\.kind) == [.feed, .diaper, .sleep])
        #expect(month.markers(for: date(12, 10), kinds: [.sleep]).map(\.kind) == [.sleep])
        #expect(month.markers(for: date(12, 10), kinds: HistoryKind.kinds(for: .pregnancy)).isEmpty)
    }

    @Test func sleepMarkerComesFromClippedTotals() {
        // Night from 20:00 on the 10th to 06:00 on the 11th: 4 h and 6 h.
        let night = SleepRecord(kind: .night, startedAt: date(12, 10, 20), endedAt: date(12, 11, 6))
        let month = history(HistoryInput(sleeps: [night]))
        #expect(month.summary(for: date(12, 10, 5))?.sleep.total == hours(4))
        #expect(month.markers(for: date(12, 10), kinds: [.sleep]).map(\.level) == [.low])
        #expect(month.markers(for: date(12, 11), kinds: [.sleep]).map(\.level) == [.high])
    }

    @Test func highBloodPressureIsFlagged() {
        let input = HistoryInput(bloodPressure: [
            BPRecord(systolic: 118, diastolic: 76, measuredAt: date(12, 10, 9)),
            BPRecord(systolic: 144, diastolic: 94, measuredAt: date(12, 11, 9)),
        ])
        let month = history(input)
        #expect(month.markers(for: date(12, 10), kinds: [.bloodPressure]).first?.isAlert == false)
        #expect(month.markers(for: date(12, 11), kinds: [.bloodPressure]).first?.isAlert == true)
    }

    @Test func daysOutsideTheMonthHaveNoSummary() {
        let month = history(HistoryInput())
        #expect(month.summary(for: date(11, 30)) == nil)
        #expect(month.summary(for: date(1, 1, year: 2027)) == nil)
        #expect(month.summaries.count == 31)
    }
}

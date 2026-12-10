import Foundation
import Testing
@testable import NestieCore

@Suite("Today")
struct TodayTests {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)

    private func ago(_ seconds: Int) -> Date {
        now.addingTimeInterval(-TimeInterval(seconds))
    }

    private func status(
        feeds: [FeedRecord] = [],
        diapers: [DiaperRecord] = [],
        sleeps: [SleepRecord] = []
    ) -> TodayStatus {
        TodayStatus(feeds: feeds, diapers: diapers, sleeps: sleeps, now: now)
    }

    // MARK: - Status

    @Test func emptyHistoryHasNothingToShow() {
        let result = status()
        #expect(result.sinceLastFeed == nil)
        #expect(result.sinceLastDiaper == nil)
        #expect(result.sleep == .unknown)
        #expect(result.isEmpty)
    }

    @Test func sinceLastFeedCountsFromTheLatestStart() {
        let result = status(feeds: [
            FeedRecord(kind: .bottle, startedAt: ago(3 * 3600)),
            FeedRecord(kind: .breast, startedAt: ago(90 * 60), nursing: TimeInterval(10 * 60)),
        ])
        #expect(result.sinceLastFeed == TimeInterval(90 * 60))
        #expect(!result.isEmpty)
    }

    @Test func sinceLastDiaperCountsFromTheLatestChange() {
        let result = status(diapers: [
            DiaperRecord(kind: .wet, changedAt: ago(5 * 3600)),
            DiaperRecord(kind: .both, changedAt: ago(40 * 60)),
        ])
        #expect(result.sinceLastDiaper == TimeInterval(40 * 60))
    }

    @Test func futureEntriesAreIgnored() {
        let result = status(
            feeds: [FeedRecord(kind: .bottle, startedAt: ago(-600))],
            diapers: [DiaperRecord(kind: .wet, changedAt: ago(-600))]
        )
        #expect(result.sinceLastFeed == nil)
        #expect(result.sinceLastDiaper == nil)
    }

    @Test func runningSleepReportsAsleep() {
        let result = status(sleeps: [
            SleepRecord(kind: .nap, startedAt: ago(5 * 3600), endedAt: ago(4 * 3600)),
            SleepRecord(kind: .nap, startedAt: ago(30 * 60)),
        ])
        #expect(result.sleep == .asleep(for: TimeInterval(30 * 60)))
    }

    @Test func finishedSleepReportsAwakeSinceLastWake() {
        let result = status(sleeps: [
            SleepRecord(kind: .night, startedAt: ago(10 * 3600), endedAt: ago(4 * 3600)),
            SleepRecord(kind: .nap, startedAt: ago(100 * 60), endedAt: ago(20 * 60)),
        ])
        #expect(result.sleep == .awake(for: TimeInterval(20 * 60)))
    }

    @Test func aSleepThatHasNotStartedYetDoesNotCount() {
        let result = status(sleeps: [SleepRecord(kind: .nap, startedAt: ago(-600))])
        #expect(result.sleep == .unknown)
    }

    // MARK: - Greeting

    private func greeting(hour: Int) -> String {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0) ?? .gmt
        let date = calendar.date(from: DateComponents(year: 2026, month: 12, day: 10, hour: hour)) ?? now
        return TodayGreeting.phrase(at: date, calendar: calendar)
    }

    @Test func greetingFollowsTheHour() {
        #expect(greeting(hour: 5) == "Good morning")
        #expect(greeting(hour: 11) == "Good morning")
        #expect(greeting(hour: 12) == "Good afternoon")
        #expect(greeting(hour: 16) == "Good afternoon")
        #expect(greeting(hour: 17) == "Good evening")
        #expect(greeting(hour: 21) == "Good evening")
    }

    @Test func smallHoursGetANeutralGreeting() {
        #expect(greeting(hour: 22) == "Hello")
        #expect(greeting(hour: 3) == "Hello")
        #expect(greeting(hour: 4) == "Hello")
    }
}

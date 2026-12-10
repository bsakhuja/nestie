import Foundation
import Testing
@testable import NestieCore

/// Fixed reference time so every test is deterministic.
private let t0 = Date(timeIntervalSinceReferenceDate: 800_000_000)

/// A finished contraction starting `start` seconds after `t0`.
private func done(_ start: TimeInterval, lasting duration: TimeInterval) -> ContractionSample {
    ContractionSample(startedAt: t0 + start, endedAt: t0 + start + duration)
}

private func active(_ start: TimeInterval) -> ContractionSample {
    ContractionSample(startedAt: t0 + start)
}

/// `count` finished contractions every `every` seconds, each `lasting` long,
/// starting at `from`.
private func series(count: Int, every: TimeInterval, lasting: TimeInterval, from: TimeInterval = 0) -> [ContractionSample] {
    (0..<count).map { done(from + Double($0) * every, lasting: lasting) }
}

@Suite("ContractionStats: summary")
struct SummaryTests {
    @Test func empty() {
        let stats = ContractionStats(contractions: [ContractionSample](), now: t0)
        #expect(stats.count == 0)
        #expect(stats.averageDuration == nil)
        #expect(stats.averageInterval == nil)
        #expect(stats.lastInterval == nil)
        #expect(stats.fiveOneOne == .none)
    }

    @Test func singleFinished() {
        let stats = ContractionStats(contractions: [done(0, lasting: 45)], now: t0 + 120)
        #expect(stats.count == 1)
        #expect(stats.averageDuration == 45)
        #expect(stats.averageInterval == nil)
        #expect(stats.lastInterval == nil)
    }

    @Test func singleActiveCountsButHasNoDuration() {
        let stats = ContractionStats(contractions: [active(0)], now: t0 + 30)
        #expect(stats.count == 1)
        #expect(stats.averageDuration == nil)
        #expect(stats.averageInterval == nil)
    }

    @Test func activeContributesIntervalButNotDuration() {
        let input = [done(0, lasting: 60), done(300, lasting: 40), active(600)]
        let stats = ContractionStats(contractions: input, now: t0 + 610)
        #expect(stats.count == 3)
        #expect(stats.averageDuration == 50)
        #expect(stats.averageInterval == 300)
        #expect(stats.lastInterval == 300)
    }

    @Test func intervalIsStartToStartNotEndToStart() {
        // 90s contraction, next one starts 4 min after the first started.
        let stats = ContractionStats(contractions: [done(0, lasting: 90), done(240, lasting: 60)], now: t0 + 400)
        #expect(stats.averageInterval == 240)
    }

    @Test func outOfOrderInputMatchesSorted() {
        let sorted = [done(0, lasting: 50), done(200, lasting: 70), done(500, lasting: 60), active(800)]
        let shuffled = [sorted[2], sorted[3], sorted[0], sorted[1]]
        let now = t0 + 820
        #expect(ContractionStats(contractions: shuffled, now: now) == ContractionStats(contractions: sorted, now: now))
        #expect(ContractionStats(contractions: shuffled, now: now).averageInterval == TimeInterval(200 + 300 + 300) / 3)
    }

    @Test func contractionsOlderThanWindowAreExcluded() {
        // Two contractions 90 minutes apart; only the recent one is in a 60-minute window.
        let input = [done(0, lasting: 60), done(90 * 60, lasting: 30)]
        let stats = ContractionStats(contractions: input, now: t0 + 91 * 60)
        #expect(stats.count == 1)
        #expect(stats.averageDuration == 30)
        // The interval spans the window edge, so it isn't averaged...
        #expect(stats.averageInterval == nil)
        // ...but the most recent interval is still reported.
        #expect(stats.lastInterval == TimeInterval(90 * 60))
    }

    @Test func windowBoundaryIsExclusiveAtTheOldEnd() {
        let stats = ContractionStats(contractions: [done(0, lasting: 60)], now: t0 + 3600)
        #expect(stats.count == 0)
        let justInside = ContractionStats(contractions: [done(0, lasting: 60)], now: t0 + 3599)
        #expect(justInside.count == 1)
    }

    @Test func futureStartsAreIgnored() {
        let stats = ContractionStats(contractions: [done(0, lasting: 60), done(600, lasting: 60)], now: t0 + 300)
        #expect(stats.count == 1)
        #expect(stats.averageInterval == nil)
    }

    @Test func negativeDurationFromBadEditIsIgnored() {
        let broken = ContractionSample(startedAt: t0 + 100, endedAt: t0 + 50)
        let stats = ContractionStats(contractions: [done(0, lasting: 40), broken], now: t0 + 200)
        #expect(broken.duration == nil)
        #expect(stats.averageDuration == 40)
        #expect(stats.count == 2)
    }

    @Test func customWindow() {
        let input = series(count: 4, every: 600, lasting: 60) // starts at 0, 10, 20, 30 min
        let stats = ContractionStats(contractions: input, now: t0 + 31 * 60, window: 15 * 60)
        #expect(stats.count == 2)
        #expect(stats.averageInterval == 600)
    }
}

@Suite("ContractionStats: timeline")
struct TimelineTests {
    @Test func newestFirstWithIntervals() {
        let input = [done(300, lasting: 60), done(0, lasting: 60), active(540)]
        let rows = ContractionStats.timeline(input)
        #expect(rows.map(\.contraction.startedAt) == [t0 + 540, t0 + 300, t0])
        #expect(rows.map(\.intervalSincePrevious) == [240, 300, nil])
    }

    @Test func emptyTimeline() {
        #expect(ContractionStats.timeline([ContractionSample]()).isEmpty)
    }
}

@Suite("5-1-1 indicator")
struct FiveOneOneTests {
    let rule = FiveOneOneRule.standard

    @Test func metAfterAnHourOfQualifyingContractions() {
        // Starts at 0, 5, ..., 60 min: 13 contractions spanning 60 minutes.
        let input = series(count: 13, every: 300, lasting: 65)
        let status = ContractionStats(contractions: input, now: t0 + 3600 + 70).fiveOneOne
        #expect(status.isMet)
        #expect(status.streakCount == 13)
        #expect(status.sustained == 3600)
        #expect(status.progress == 1)
    }

    @Test func partialProgress() {
        let input = series(count: 7, every: 300, lasting: 60) // spans 30 minutes
        let status = ContractionStats(contractions: input, now: t0 + 1800 + 70).fiveOneOne
        #expect(!status.isMet)
        #expect(status.streakCount == 7)
        #expect(status.progress == 0.5)
    }

    @Test func toleranceAllowsAboutFiveAndAboutOne() {
        // 5:30 apart and 50s long sit exactly on the standard tolerances.
        let input = series(count: 3, every: 330, lasting: 50)
        let status = ContractionStats(contractions: input, now: t0 + 700).fiveOneOne
        #expect(status.streakCount == 3)
    }

    @Test func intervalTooLongBreaksStreak() {
        let early = series(count: 4, every: 300, lasting: 60)        // 0..15 min
        let late = series(count: 3, every: 300, lasting: 60, from: 15 * 60 + 400) // gap of 400s + ...
        let input = early + late
        let lastStart = late.last!.startedAt
        let status = ContractionStats(contractions: input, now: lastStart + 70).fiveOneOne
        #expect(status.streakCount == 3)
        #expect(status.sustained == 600)
    }

    @Test func shortContractionBreaksStreak() {
        var input = series(count: 6, every: 300, lasting: 60)
        input[2] = done(600, lasting: 30)
        let status = ContractionStats(contractions: input, now: t0 + 1500 + 70).fiveOneOne
        #expect(status.streakCount == 3) // indexes 3, 4, 5
    }

    @Test func newestTooShortMeansNoStreak() {
        var input = series(count: 6, every: 300, lasting: 60)
        input[5] = done(1500, lasting: 20)
        let status = ContractionStats(contractions: input, now: t0 + 1600).fiveOneOne
        #expect(status == .none)
    }

    @Test func staleWhenContractionsStop() {
        let input = series(count: 13, every: 300, lasting: 60)
        let status = ContractionStats(contractions: input, now: t0 + 3600 + 20 * 60).fiveOneOne
        #expect(status == .none)
    }

    @Test func activeContractionKeepsStreakAliveButIsNotCounted() {
        let input = series(count: 5, every: 300, lasting: 60) + [active(1500)]
        let status = ContractionStats(contractions: input, now: t0 + 1520).fiveOneOne
        #expect(status.streakCount == 5)
        #expect(status.sustained == 1200)
    }

    @Test func activeAfterLongGapBreaksStreak() {
        let input = series(count: 5, every: 300, lasting: 60) + [active(1200 + 20 * 60)]
        let status = ContractionStats(contractions: input, now: t0 + 2400 + 10).fiveOneOne
        #expect(status == .none)
    }

    @Test func onlyActiveContraction() {
        #expect(ContractionStats(contractions: [active(0)], now: t0 + 10).fiveOneOne == .none)
    }

    @Test func singleQualifyingContractionHasNoSustainedTime() {
        let status = ContractionStats(contractions: [done(0, lasting: 60)], now: t0 + 90).fiveOneOne
        #expect(status.streakCount == 1)
        #expect(status.sustained == 0)
        #expect(!status.isMet)
    }

    @Test func customRuleFourOneOne() {
        let fourOneOne = FiveOneOneRule(maxInterval: 240, minDuration: 60, sustainedFor: 3600)
        #expect(fourOneOne.label == "4-1-1")
        let input = series(count: 13, every: 300, lasting: 60)
        let status = ContractionStats(contractions: input, now: t0 + 3600 + 70, rule: fourOneOne).fiveOneOne
        #expect(status.streakCount == 1)
        #expect(!status.isMet)
    }

    @Test func standardLabel() {
        #expect(FiveOneOneRule.standard.label == "5-1-1")
    }
}

@Suite("Formatting and export")
struct ExportTests {
    @Test(arguments: [
        (0.0, "0:00"), (5.9, "0:05"), (65, "1:05"), (600, "10:00"), (3723, "1:02:03"), (-4, "0:00"),
    ])
    func clock(input: TimeInterval, expected: String) {
        #expect(DurationFormat.clock(input) == expected)
    }

    @Test func csv() throws {
        let utc = try #require(TimeZone(identifier: "UTC"))
        let start = Date(timeIntervalSince1970: 1_800_000_000) // 2027-01-15T08:00:00Z
        let input = [
            ContractionSample(startedAt: start + 300, endedAt: nil),
            ContractionSample(startedAt: start, endedAt: start + 62),
        ]
        let lines = ContractionExport.csv(input, timeZone: utc).split(separator: "\n").map(String.init)
        #expect(lines == [
            "start,end,duration_seconds,interval_seconds,duration,interval",
            "2027-01-15T08:00:00Z,2027-01-15T08:01:02Z,62,,1:02,",
            "2027-01-15T08:05:00Z,,,300,,5:00",
        ])
    }

    @Test func plainTextIncludesSummaryAndRows() throws {
        let utc = try #require(TimeZone(identifier: "UTC"))
        let input = series(count: 3, every: 300, lasting: 60)
        let now = t0 + 700
        let stats = ContractionStats(contractions: input, now: now)
        let text = ContractionExport.plainText(
            input, stats: stats, timeZone: utc, locale: Locale(identifier: "en_US_POSIX")
        )
        #expect(text.contains("Count: 3"))
        #expect(text.contains("Average duration: 1:00"))
        #expect(text.contains("Average interval (start to start): 5:00"))
        #expect(text.contains("5-1-1 pattern held for: 10:00"))
        #expect(text.components(separatedBy: "\n").filter { $0.contains("1:00      ") }.count == 3)
    }
}

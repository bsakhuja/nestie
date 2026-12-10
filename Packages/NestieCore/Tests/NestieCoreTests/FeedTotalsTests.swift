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

@Suite("DailyTotals")
struct DailyTotalsTests {
    @Test func empty() {
        let totals = DailyTotals(feeds: [], diapers: [], on: midnight, calendar: utc)
        #expect(totals.feeds == 0)
        #expect(totals.nursingTime == TimeInterval(0))
        #expect(totals.bottleML == 0)
        #expect(totals.diapers == 0)
    }

    @Test func countsOnlyTheGivenDay() {
        let feeds = [
            FeedRecord(kind: .breast, startedAt: at(hours: -0.5), nursing: 600),  // yesterday
            FeedRecord(kind: .breast, startedAt: at(hours: 1), nursing: 900),
            FeedRecord(kind: .bottle, startedAt: at(hours: 4), amountML: 90),
            FeedRecord(kind: .bottle, startedAt: at(hours: 7), amountML: 120),
            FeedRecord(kind: .breast, startedAt: at(hours: 24.5), nursing: 300),  // tomorrow
        ]
        let totals = DailyTotals(feeds: feeds, diapers: [], on: at(hours: 12), calendar: utc)
        #expect(totals.feeds == 3)
        #expect(totals.nursingSessions == 1)
        #expect(totals.nursingTime == TimeInterval(900))
        #expect(totals.bottles == 2)
        #expect(totals.bottleML == 210)
    }

    @Test func feedCountsOnTheDayItStarted() {
        // Starts 23:50, runs past midnight.
        let feed = FeedRecord(kind: .breast, startedAt: at(hours: 23 + 50.0 / 60), nursing: 1200)
        let today = DailyTotals(feeds: [feed], diapers: [], on: midnight, calendar: utc)
        let tomorrow = DailyTotals(feeds: [feed], diapers: [], on: at(hours: 25), calendar: utc)
        #expect(today.feeds == 1)
        #expect(tomorrow.feeds == 0)
    }

    @Test func bothDiaperCountsTowardWetAndDirty() {
        let diapers = [
            DiaperRecord(kind: .wet, changedAt: at(hours: 1)),
            DiaperRecord(kind: .wet, changedAt: at(hours: 3)),
            DiaperRecord(kind: .dirty, changedAt: at(hours: 5)),
            DiaperRecord(kind: .both, changedAt: at(hours: 8)),
        ]
        let totals = DailyTotals(feeds: [], diapers: diapers, on: midnight, calendar: utc)
        #expect(totals.diapers == 4)
        #expect(totals.wet == 3)
        #expect(totals.dirty == 2)
    }

    @Test func bottleWithoutAmountCountsButAddsNoVolume() {
        let feeds = [FeedRecord(kind: .bottle, startedAt: at(hours: 2))]
        let totals = DailyTotals(feeds: feeds, diapers: [], on: midnight, calendar: utc)
        #expect(totals.bottles == 1)
        #expect(totals.bottleML == 0)
    }

    @Test func lastFeedIgnoresFutureEntries() {
        let feeds = [
            FeedRecord(kind: .breast, startedAt: at(hours: 1)),
            FeedRecord(kind: .bottle, startedAt: at(hours: 3)),
            FeedRecord(kind: .bottle, startedAt: at(hours: 9)),  // bad edit, in the future
        ]
        #expect(FeedHistory.lastFeedStart(feeds, now: at(hours: 4)) == at(hours: 3))
        #expect(FeedHistory.lastFeedStart([], now: at(hours: 4)) == nil)
    }
}

@Suite("DayGrouping")
struct DayGroupingTests {
    @Test func groupsNewestDayAndItemFirst() {
        let dates = [at(hours: 1), at(hours: -2), at(hours: 5), at(hours: 26), at(hours: -20)]
        let groups = DayGrouping.group(dates, calendar: utc) { $0 }
        #expect(groups.map(\.day) == [at(hours: 24), midnight, at(hours: -24)])
        #expect(groups[0].items == [at(hours: 26)])
        #expect(groups[1].items == [at(hours: 5), at(hours: 1)])
        #expect(groups[2].items == [at(hours: -2), at(hours: -20)])
    }

    @Test func empty() {
        #expect(DayGrouping.group([Date](), calendar: utc) { $0 }.isEmpty)
    }
}

@Suite("VolumeUnit")
struct VolumeUnitTests {
    @Test func roundTrips() {
        for unit in VolumeUnit.allCases {
            #expect(abs(unit.toML(unit.fromML(120)) - 120) < 0.0001)
        }
    }

    @Test func formatsSnappedToStep() {
        #expect(VolumeUnit.ounces.format(ml: 90) == "3 oz")
        #expect(VolumeUnit.ounces.format(ml: VolumeUnit.ounces.toML(3.5)) == "3.5 oz")
        #expect(VolumeUnit.milliliters.format(ml: 88) == "90 mL")
        #expect(VolumeUnit.milliliters.format(ml: 120) == "120 mL")
    }

    @Test func localeDefault() {
        #expect(VolumeUnit.default(for: Locale(identifier: "en_US")) == .ounces)
        #expect(VolumeUnit.default(for: Locale(identifier: "en_GB")) == .milliliters)
        #expect(VolumeUnit.default(for: Locale(identifier: "fr_FR")) == .milliliters)
    }

    @Test func persistedRawValuesAreStable() {
        #expect(VolumeUnit.milliliters.rawValue == "milliliters")
        #expect(VolumeUnit.ounces.rawValue == "ounces")
    }
}

@Suite("DurationFormat.short")
struct DurationShortTests {
    @Test func formats() {
        #expect(DurationFormat.short(0) == "<1m")
        #expect(DurationFormat.short(59) == "<1m")
        #expect(DurationFormat.short(60) == "1m")
        #expect(DurationFormat.short(TimeInterval(8 * 60 + 59)) == "8m")
        #expect(DurationFormat.short(TimeInterval(65 * 60)) == "1h 5m")
        #expect(DurationFormat.short(TimeInterval(2 * 3600)) == "2h")
        #expect(DurationFormat.short(-30) == "<1m")
    }
}

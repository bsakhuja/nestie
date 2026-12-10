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
private func at(hours: Double) -> Date { midnight.addingTimeInterval(TimeInterval(hours * 3600)) }
private func reading(_ s: Int, _ d: Int, hours: Double = 12) -> BPRecord {
    BPRecord(systolic: s, diastolic: d, measuredAt: at(hours: hours))
}

@Suite("BPCategory")
struct BPCategoryTests {
    @Test(arguments: [
        (110, 70, BPCategory.normal), (90, 60, .normal), (89, 70, .low), (110, 59, .low),
        (120, 70, .elevated), (110, 80, .elevated), (139, 89, .elevated),
        (140, 80, .high), (120, 90, .high), (159, 109, .high),
        (160, 80, .severe), (130, 110, .severe), (180, 120, .severe),
    ])
    func classify(systolic: Int, diastolic: Int, expected: BPCategory) {
        #expect(BPCategory.classify(systolic: systolic, diastolic: diastolic) == expected)
    }

    @Test func thresholdsMatchPublishedGuidance() {
        #expect(BPThreshold.highSystolic == 140)
        #expect(BPThreshold.highDiastolic == 90)
        #expect(BPThreshold.severeSystolic == 160)
        #expect(BPThreshold.severeDiastolic == 110)
        #expect(BPThreshold.confirmationGap == TimeInterval(4 * 3600))
    }

    @Test func ordering() {
        #expect(BPCategory.severe > .high)
        #expect(BPCategory.high > .elevated)
        #expect(BPCategory.low < .normal)
    }
}

@Suite("BPAssessor")
struct BPAssessorTests {
    @Test func severeIsUrgent() {
        let result = BPAssessor.assess(reading(165, 100))
        #expect(result.isUrgent)
        #expect(result.showsWarningSymptoms)
    }

    @Test func singleHighIsNotConfirmed() {
        let result = BPAssessor.assess(reading(142, 88))
        #expect(result.category == .high)
        #expect(!result.isConfirmedHigh)
        #expect(!result.isUrgent)
    }

    @Test func highFourHoursAfterEarlierHighIsConfirmed() {
        let earlier = reading(145, 92, hours: 8)
        let result = BPAssessor.assess(reading(141, 91, hours: 12), among: [earlier])
        #expect(result.isConfirmedHigh)
    }

    @Test func highLessThanFourHoursAfterEarlierHighIsNotConfirmed() {
        let earlier = reading(145, 92, hours: 9)
        let result = BPAssessor.assess(reading(141, 91, hours: 12), among: [earlier])
        #expect(!result.isConfirmedHigh)
    }

    @Test func earlierNormalReadingDoesNotConfirm() {
        let earlier = reading(115, 72, hours: 4)
        #expect(!BPAssessor.assess(reading(142, 92, hours: 12), among: [earlier]).isConfirmedHigh)
    }

    @Test func laterReadingsAreIgnored() {
        let later = reading(150, 95, hours: 20)
        #expect(!BPAssessor.assess(reading(142, 92, hours: 12), among: [later]).isConfirmedHigh)
    }

    @Test func staleHighOutsideWindowIsIgnored() {
        let old = reading(150, 95, hours: 12 - 24 * 8)
        #expect(!BPAssessor.assess(reading(142, 92, hours: 12), among: [old]).isConfirmedHigh)
    }

    @Test func normalAndLowHaveNoWarningSymptoms() {
        #expect(!BPAssessor.assess(reading(110, 70)).showsWarningSymptoms)
        #expect(!BPAssessor.assess(reading(85, 55)).showsWarningSymptoms)
    }

    @Test func everyCategoryHasAdvice() {
        for (s, d) in [(85, 55), (110, 70), (125, 78), (145, 92), (165, 112)] {
            let result = BPAssessor.assess(reading(s, d))
            #expect(!result.summary.isEmpty)
            #expect(!result.recommendations.isEmpty)
        }
    }
}

@Suite("BPValidation")
struct BPValidationTests {
    @Test func acceptsTypicalValues() {
        #expect(BPValidation.message(systolic: 118, diastolic: 76, pulse: 80) == nil)
        #expect(BPValidation.message(systolic: 118, diastolic: 76, pulse: nil) == nil)
    }

    @Test func rejectsTypos() {
        #expect(BPValidation.message(systolic: 12, diastolic: 76, pulse: nil) != nil)
        #expect(BPValidation.message(systolic: 118, diastolic: 7, pulse: nil) != nil)
        #expect(BPValidation.message(systolic: 76, diastolic: 118, pulse: nil) != nil)
        #expect(BPValidation.message(systolic: 118, diastolic: 76, pulse: 400) != nil)
    }
}

@Suite("BPTrend")
struct BPTrendTests {
    private let now = at(hours: 15)

    @Test func windowIncludesTodayAndExcludesOlder() {
        let records = [
            reading(110, 70, hours: 10),                 // today
            reading(112, 72, hours: 10 - 24 * 6),        // 6 days ago: in 7-day window
            reading(114, 74, hours: 10 - 24 * 7),        // 7 days ago: out
            reading(116, 76, hours: 20),                 // future: out
        ]
        let window = BPTrend.window(records, days: 7, now: now, calendar: utc)
        #expect(window.map(\.systolic) == [112, 110])
    }

    @Test func summaryAveragesAndCountsHigh() {
        let records = [reading(110, 70, hours: 1), reading(150, 95, hours: 2), reading(120, 80, hours: 3)]
        let summary = BPTrend.summary(records, days: 7, now: now, calendar: utc)
        #expect(summary?.count == 3)
        #expect(summary?.averageSystolic == 127)
        #expect(summary?.averageDiastolic == 82)
        #expect(summary?.highestSystolic == 150)
        #expect(summary?.highCount == 1)
    }

    @Test func emptyWindowHasNoSummary() {
        #expect(BPTrend.summary([], days: 30, now: now, calendar: utc) == nil)
    }
}

@Suite("BPHealthImport")
struct BPHealthImportTests {
    private func sample(_ uuid: UUID = UUID(), external: UUID? = nil, _ s: Int = 118, _ d: Int = 76, hours: Double = 5) -> HealthBPSample {
        HealthBPSample(healthUUID: uuid, externalID: external, systolic: s, diastolic: d, measuredAt: at(hours: hours))
    }

    @Test func skipsKnownHealthUUIDs() {
        let known = UUID()
        let result = BPHealthImport.newSamples(from: [sample(known), sample()], knownHealthUUIDs: [known], knownReadingIDs: [])
        #expect(result.count == 1)
    }

    @Test func skipsSamplesNestieWrote() {
        let mine = UUID()
        let result = BPHealthImport.newSamples(from: [sample(external: mine)], knownHealthUUIDs: [], knownReadingIDs: [mine])
        #expect(result.isEmpty)
    }

    @Test func skipsImplausibleAndDuplicates() {
        let dup = UUID()
        let result = BPHealthImport.newSamples(
            from: [sample(dup), sample(dup), sample(UUID(), 5, 3)], knownHealthUUIDs: [], knownReadingIDs: [])
        #expect(result.count == 1)
    }

    @Test func returnsOldestFirst() {
        let result = BPHealthImport.newSamples(
            from: [sample(hours: 9), sample(hours: 2)], knownHealthUUIDs: [], knownReadingIDs: [])
        #expect(result.map(\.measuredAt) == [at(hours: 2), at(hours: 9)])
    }
}

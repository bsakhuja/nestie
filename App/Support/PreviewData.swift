import Foundation
import NestieCore
import SwiftData

/// Seeded sample data for previews and the `-seedSampleData` launch argument.
@MainActor
enum PreviewData {
    enum Scenario {
        case empty
        /// Irregular early contractions settling into ~5 minutes apart, with
        /// one running now.
        case inProgress
        /// A full hour of 5-1-1-qualifying contractions.
        case patternMet
        /// Two days of feeds and diapers, no contractions.
        case feeding
        /// `feeding`, plus a nursing session running on the right side.
        case nursing
        /// Three days of nights and naps, none running.
        case sleep
        /// `sleep`, plus a nap running now.
        case sleeping
        /// Two weeks of readings: mostly normal, drifting up, ending with a
        /// repeated high pair a few hours apart.
        case bloodPressure
        /// Eight weeks of everything, for scroll, chart and stats
        /// performance: feeds, diapers, sleep, readings, and a few old labors.
        case heavyHistory
    }

    static func container(scenario: Scenario = .inProgress, now: Date = .now) -> ModelContainer {
        do {
            let container = try ModelContainer.nestie(inMemory: true)
            seed(into: container.mainContext, scenario: scenario, now: now)
            return container
        } catch {
            fatalError("Preview container failed: \(error)")
        }
    }

    /// (start offset from now in seconds, duration in seconds or nil if active)
    static func offsets(for scenario: Scenario) -> [(TimeInterval, TimeInterval?)] {
        switch scenario {
        case .empty:
            return []
        case .inProgress:
            return [
                (-95 * 60, 35), (-82 * 60, 40), (-70 * 60, 42), (-61 * 60, 45),
                (-52 * 60, 50), (-45 * 60, 55), (-38 * 60, 58), (-32 * 60, 62),
                (-27 * 60, 60), (-22 * 60, 64), (-17 * 60, 61), (-12 * 60, 66),
                (-7 * 60, 63), (-45, nil),
            ]
        case .patternMet:
            return (0...13).map { i in (Double(-65 * 60 + i * 290), 65) }
        case .feeding, .nursing, .sleep, .sleeping, .bloodPressure, .heavyHistory:
            return []
        }
    }

    static func seed(into context: ModelContext, scenario: Scenario, now: Date) {
        switch scenario {
        case .feeding:
            seedFeeding(into: context, now: now, nursingNow: false)
            return
        case .nursing:
            seedFeeding(into: context, now: now, nursingNow: true)
            return
        case .sleep:
            seedSleep(into: context, now: now, sleepingNow: false)
            return
        case .sleeping:
            seedSleep(into: context, now: now, sleepingNow: true)
            return
        case .bloodPressure:
            seedBloodPressure(into: context, now: now)
            return
        case .heavyHistory:
            seedHeavyHistory(into: context, now: now)
            return
        case .empty, .inProgress, .patternMet:
            break
        }
        let plan = offsets(for: scenario)
        guard let first = plan.first else { return }
        let session = LaborSession(startedAt: now.addingTimeInterval(first.0))
        context.insert(session)
        for (start, duration) in plan {
            let startedAt = now.addingTimeInterval(start)
            let contraction = Contraction(
                startedAt: startedAt,
                endedAt: duration.map { startedAt.addingTimeInterval($0) },
                session: session
            )
            context.insert(contraction)
        }
        try? context.save()
    }

    /// Reuses the two-day, three-day and two-week seeders back to back so
    /// each stays the single place to change its data.
    static func seedHeavyHistory(into context: ModelContext, now: Date) {
        let day: TimeInterval = 24 * 3600
        for block in 0..<28 {
            seedFeeding(into: context, now: now.addingTimeInterval(-Double(block) * 2 * day), nursingNow: false)
        }
        for block in 0..<19 {
            seedSleep(into: context, now: now.addingTimeInterval(-Double(block) * 3 * day), sleepingNow: false)
        }
        for block in 0..<4 {
            seedBloodPressure(into: context, now: now.addingTimeInterval(-Double(block) * 14 * day))
        }
        for block in 1...3 {
            seed(into: context, scenario: .patternMet, now: now.addingTimeInterval(-Double(block) * 12 * day))
        }
    }

    /// Roughly every three hours for two days: alternating nursing and
    /// bottles, a diaper after most feeds.
    static func seedFeeding(into context: ModelContext, now: Date, nursingNow: Bool) {
        let hour: TimeInterval = 3600
        var side = BreastSide.left
        for step in 1...16 {
            let start = now.addingTimeInterval(-Double(step) * 3 * hour)
            if step.isMultiple(of: 3) {
                let feed = Feed(kind: .bottle, startedAt: start, endedAt: start)
                feed.amountML = step.isMultiple(of: 2) ? 90 : 120
                feed.bottleContent = step.isMultiple(of: 2) ? .formula : .breastMilk
                context.insert(feed)
            } else {
                let left = TimeInterval(8 * 60 + step * 17)
                let right = TimeInterval(6 * 60 + step * 23)
                let feed = Feed(kind: .breast, startedAt: start, endedAt: start.addingTimeInterval(left + right))
                feed.nursing = NursingTimer(left: left, right: right, lastSide: side)
                context.insert(feed)
                side = side.other
            }
            if !step.isMultiple(of: 4) {
                let kind: DiaperKind = step.isMultiple(of: 5) ? .both : (step.isMultiple(of: 3) ? .dirty : .wet)
                context.insert(Diaper(kind: kind, changedAt: start.addingTimeInterval(40 * 60)))
            }
        }
        if nursingNow {
            let start = now.addingTimeInterval(-11 * 60)
            let feed = Feed(kind: .breast, startedAt: start)
            var timer = NursingTimer.started(on: .left, at: start)
            timer.switchSide(at: start.addingTimeInterval(7 * 60))
            feed.nursing = timer
            context.insert(feed)
        }
        try? context.save()
    }

    /// Three days of one overnight sleep and a few naps; optionally a nap
    /// that started 25 minutes ago and is still running.
    static func seedSleep(into context: ModelContext, now: Date, sleepingNow: Bool) {
        let hour: TimeInterval = 3600
        let calendar = Calendar.current
        for daysAgo in 0...2 {
            let day = calendar.startOfDay(for: now.addingTimeInterval(-Double(daysAgo) * 24 * hour))
            // Night: 20:30 the evening before to 05:50.
            let nightStart = day.addingTimeInterval(-3.5 * hour)
            let nightEnd = day.addingTimeInterval(5.8 * hour)
            if nightEnd < now { context.insert(Sleep(kind: .night, startedAt: nightStart, endedAt: nightEnd)) }
            for (offset, length) in [(8.5, 1.25), (12.0, 1.5), (15.5, 0.75)] {
                let start = day.addingTimeInterval(offset * hour)
                let end = start.addingTimeInterval(length * hour)
                guard end < now.addingTimeInterval(-hour) else { continue }
                context.insert(Sleep(kind: .nap, startedAt: start, endedAt: end))
            }
        }
        if sleepingNow {
            context.insert(Sleep(kind: .nap, startedAt: now.addingTimeInterval(-25 * 60)))
        }
        try? context.save()
    }

    /// Morning and evening readings for 14 days, trending up, with a high
    /// pair (148/94, then 144/92 four and a half hours later) just before `now`.
    static func seedBloodPressure(into context: ModelContext, now: Date) {
        let calendar = Calendar.current
        for daysAgo in (1...14).reversed() {
            let day = calendar.startOfDay(for: now.addingTimeInterval(-Double(daysAgo) * 24 * 3600))
            let drift = (14 - daysAgo) / 3
            let morning = BloodPressureReading(systolic: 108 + drift + daysAgo % 3, diastolic: 68 + drift / 2, pulse: 76 + daysAgo % 4, measuredAt: day.addingTimeInterval(8 * 3600))
            morning.position = .sitting
            morning.arm = .left
            context.insert(morning)
            if daysAgo % 2 == 0 {
                context.insert(BloodPressureReading(systolic: 112 + drift, diastolic: 72 + drift / 2, measuredAt: day.addingTimeInterval(19 * 3600)))
            }
        }
        context.insert(BloodPressureReading(systolic: 148, diastolic: 94, pulse: 88, measuredAt: now.addingTimeInterval(-TimeInterval(5 * 3600))))
        context.insert(BloodPressureReading(systolic: 144, diastolic: 92, pulse: 84, measuredAt: now.addingTimeInterval(-TimeInterval(30 * 60))))
        try? context.save()
    }
}

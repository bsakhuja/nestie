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
        case .feeding, .nursing, .sleep, .sleeping:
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
}

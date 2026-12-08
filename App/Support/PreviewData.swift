import Foundation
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
        }
    }

    static func seed(into context: ModelContext, scenario: Scenario, now: Date) {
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
}

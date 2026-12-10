import ActivityKit
import Foundation
import NestieCore
import os

/// Owns the single contraction Live Activity. Driven from a value snapshot of
/// the store, so starts/stops, edits, deletes and (later) sync all converge
/// on the same state.
///
/// Lifecycle:
/// - Starts when a contraction starts (in the app, or from Shortcuts).
/// - Stays up between contractions, showing time since the last start and a
///   Start button, because that's when you need to glance at it.
/// - Ends when you clear the session, or when the app next runs and finds no
///   contraction started in `idleEndAfter`. iOS itself ends any Live
///   Activity after 8 hours. You can also swipe it away on the Lock Screen;
///   it comes back with the next contraction.
@MainActor
final class ContractionLiveActivity {
    static let shared = ContractionLiveActivity()

    /// End (or mark stale) once no contraction has started for this long.
    static let idleEndAfter: TimeInterval = 60 * 60

    private let logger = Logger(subsystem: "com.bsakhuja.nestie", category: "LiveActivity")
    private var lastState: ContractionActivityAttributes.ContentState?

    private var hasActivity: Bool {
        !Activity<ContractionActivityAttributes>.activities.isEmpty
    }

    /// Start, update, or end the activity to match `samples`.
    func sync(with samples: [ContractionSample], now: Date) {
        guard !samples.isEmpty else {
            end()
            return
        }

        let stats = ContractionStats(contractions: samples, now: now)
        let latest = ContractionStats.timeline(samples).first?.contraction

        // Nothing running and nothing for a while: the session is over as far
        // as the lock screen is concerned.
        if let latest, !latest.isActive, now.timeIntervalSince(latest.startedAt) > Self.idleEndAfter {
            end()
            return
        }

        let lastFinished = samples.filter { !$0.isActive }.max { $0.startedAt < $1.startedAt }
        let state = ContractionActivityAttributes.ContentState(
            activeStartedAt: samples.filter(\.isActive).map(\.startedAt).max(),
            lastStartedAt: latest?.startedAt,
            lastDuration: lastFinished?.duration,
            lastInterval: stats.lastInterval,
            countLastHour: stats.count
        )
        guard state != lastState || !hasActivity else { return }

        // If the app is suspended when contractions stop, it can't end the
        // activity; the stale date makes the system dim it instead.
        let content = ActivityContent(
            state: state,
            staleDate: (latest?.startedAt ?? now).addingTimeInterval(Self.idleEndAfter)
        )

        if hasActivity {
            lastState = state
            Task { await Self.updateAll(content) }
            return
        }

        // Only start while a contraction is running, never for an old session
        // on launch.
        guard state.activeStartedAt != nil,
              ActivityAuthorizationInfo().areActivitiesEnabled
        else { return }

        do {
            _ = try Activity.request(attributes: ContractionActivityAttributes(), content: content, pushType: nil)
            lastState = state
        } catch {
            logger.error("Live Activity request failed: \(error.localizedDescription, privacy: .public)")
        }
    }

    func end() {
        lastState = nil
        Task { await Self.endAll() }
    }

    // `Activity` isn't Sendable, so it must never cross from the main actor
    // into a task. These nonisolated helpers look the activities up and use
    // them in the same isolation domain; only the Sendable content crosses.

    nonisolated private static func updateAll(_ content: ActivityContent<ContractionActivityAttributes.ContentState>) async {
        for activity in Activity<ContractionActivityAttributes>.activities {
            await activity.update(content)
        }
    }

    nonisolated private static func endAll() async {
        for activity in Activity<ContractionActivityAttributes>.activities {
            await activity.end(nil, dismissalPolicy: .immediate)
        }
    }
}

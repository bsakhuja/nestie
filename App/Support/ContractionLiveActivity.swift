import ActivityKit
import Foundation
import NestieCore
import os

/// Owns the single contraction Live Activity. Driven from a value snapshot of
/// the store, so starts/stops, edits, deletes and (later) sync all converge
/// on the same state.
@MainActor
final class ContractionLiveActivity {
    static let shared = ContractionLiveActivity()

    /// End the activity once no contraction has started for this long.
    static let idleEndAfter: TimeInterval = 2 * 3600

    private let logger = Logger(subsystem: "com.bsakhuja.nestie", category: "LiveActivity")
    private var lastState: ContractionActivityAttributes.ContentState?

    private var current: Activity<ContractionActivityAttributes>? {
        Activity<ContractionActivityAttributes>.activities.first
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
        guard state != lastState || current == nil else { return }
        lastState = state

        // Mark stale after 2 hours without a new contraction, so the lock
        // screen doesn't show a confident-looking timer from a dead session.
        let content = ActivityContent(state: state, staleDate: (latest?.startedAt ?? now).addingTimeInterval(Self.idleEndAfter))

        if let activity = current {
            Task { await activity.update(content) }
            return
        }

        // Only start an activity while a contraction is running; don't
        // resurrect one for an old session on launch.
        guard state.activeStartedAt != nil,
              ActivityAuthorizationInfo().areActivitiesEnabled
        else { return }

        do {
            _ = try Activity.request(attributes: ContractionActivityAttributes(), content: content, pushType: nil)
        } catch {
            logger.error("Live Activity request failed: \(error.localizedDescription, privacy: .public)")
        }
    }

    func end() {
        lastState = nil
        for activity in Activity<ContractionActivityAttributes>.activities {
            Task { await activity.end(nil, dismissalPolicy: .immediate) }
        }
    }
}

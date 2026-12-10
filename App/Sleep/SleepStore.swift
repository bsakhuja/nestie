import Foundation
import NestieCore
import SwiftData

/// Mutations for sleeps. Views own the `@Query`; this keeps timestamps and
/// debouncing out of the views.
@MainActor
struct SleepStore {
    /// Same accidental double-tap guard as the nursing and contraction
    /// timers: the Start and Wake buttons swap under the thumb.
    static let doubleTapGuard: TimeInterval = 0.6
    private static var lastTapAt: Date?

    let context: ModelContext
    let clock: AppClock

    /// Starts a sleep now. No-op if one is already running.
    func start(_ kind: SleepKind, active: Sleep?) {
        guard active == nil, let now = acceptTap() else { return }
        context.insert(Sleep(kind: kind, startedAt: now))
        save()
    }

    /// Ends the running sleep now.
    func wake(_ sleep: Sleep) {
        guard sleep.isActive, let now = acceptTap() else { return }
        // Clamped so a start edited past "now" can't produce a negative sleep.
        sleep.endedAt = max(now, sleep.startedAt)
        sleep.modifiedAt = now
        save()
    }

    func log(_ kind: SleepKind, startedAt: Date, endedAt: Date) {
        context.insert(Sleep(kind: kind, startedAt: startedAt, endedAt: endedAt))
        save()
    }

    /// Edits a sleep. For a running sleep pass `endedAt: nil`; the end stays open.
    func update(_ sleep: Sleep, kind: SleepKind, startedAt: Date, endedAt: Date?) {
        sleep.kind = kind
        sleep.startedAt = startedAt
        if !sleep.isActive { sleep.endedAt = endedAt }
        sleep.modifiedAt = clock.now()
        save()
    }

    func delete(_ sleep: Sleep) {
        context.delete(sleep)
        save()
    }

    private func acceptTap() -> Date? {
        let now = clock.now()
        if let last = Self.lastTapAt, abs(now.timeIntervalSince(last)) < Self.doubleTapGuard {
            return nil
        }
        Self.lastTapAt = now
        return now
    }

    private func save() {
        do {
            try context.save()
        } catch {
            assertionFailure("Save failed: \(error)")
        }
    }
}

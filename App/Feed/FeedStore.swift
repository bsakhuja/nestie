import Foundation
import NestieCore
import SwiftData

/// Mutations for feeds and diapers. Views own the `@Query`s; this keeps
/// timestamps, timer state and debouncing out of the views.
@MainActor
struct FeedStore {
    /// Same accidental double-tap guard as the contraction timer: the
    /// nursing controls swap under the thumb right after a tap.
    static let doubleTapGuard: TimeInterval = 0.6
    private static var lastNursingActionAt: Date?

    let context: ModelContext
    let clock: AppClock

    // MARK: - Nursing

    /// Starts nursing on `side`. With a feed already running, moves that
    /// feed's timer to `side` instead of starting a second feed.
    func startNursing(on side: BreastSide, active: Feed?) {
        guard let now = acceptNursingTap() else { return }
        if let active {
            var timer = active.nursing
            timer.start(side, at: now)
            active.nursing = timer
            active.modifiedAt = now
        } else {
            let feed = Feed(kind: .breast, startedAt: now)
            feed.nursing = .started(on: side, at: now)
            context.insert(feed)
        }
        save()
    }

    func switchSide(_ feed: Feed) {
        guard let now = acceptNursingTap() else { return }
        var timer = feed.nursing
        timer.switchSide(at: now)
        feed.nursing = timer
        feed.modifiedAt = now
        save()
    }

    func stopNursing(_ feed: Feed) {
        guard let now = acceptNursingTap() else { return }
        var timer = feed.nursing
        timer.stop(at: now)
        feed.nursing = timer
        feed.endedAt = now
        feed.modifiedAt = now
        save()
    }

    // MARK: - Logging

    func logBottle(amountML: Double, content: BottleContent, at date: Date) {
        let feed = Feed(kind: .bottle, startedAt: date, endedAt: date)
        feed.amountML = amountML
        feed.bottleContent = content
        context.insert(feed)
        save()
    }

    func logBreastfeed(startedAt: Date, left: TimeInterval, right: TimeInterval, lastSide: BreastSide) {
        let feed = Feed(kind: .breast, startedAt: startedAt, endedAt: startedAt.addingTimeInterval(left + right))
        feed.nursing = NursingTimer(left: left, right: right, lastSide: lastSide)
        context.insert(feed)
        save()
    }

    func logDiaper(_ kind: DiaperKind, at date: Date) {
        context.insert(Diaper(kind: kind, changedAt: date))
        save()
    }

    // MARK: - Editing

    /// Applies an edit to a finished feed. A running nursing feed is edited
    /// through the live controls only, so its timer is never overwritten.
    func update(
        _ feed: Feed,
        kind: FeedKind,
        startedAt: Date,
        left: TimeInterval,
        right: TimeInterval,
        amountML: Double,
        content: BottleContent
    ) {
        guard !feed.isActive else { return }
        feed.kind = kind
        feed.startedAt = startedAt
        switch kind {
        case .breast:
            var timer = feed.nursing
            timer.setBanked(left: left, right: right)
            feed.nursing = timer
            feed.endedAt = startedAt.addingTimeInterval(timer.total(at: startedAt))
            feed.amountML = nil
            feed.bottleContent = nil
        case .bottle:
            feed.nursing = NursingTimer()
            feed.endedAt = startedAt
            feed.amountML = amountML
            feed.bottleContent = content
        }
        feed.modifiedAt = clock.now()
        save()
    }

    func update(_ diaper: Diaper, kind: DiaperKind, changedAt: Date) {
        diaper.kind = kind
        diaper.changedAt = changedAt
        diaper.modifiedAt = clock.now()
        save()
    }

    func delete(_ feed: Feed) {
        context.delete(feed)
        save()
    }

    func delete(_ diaper: Diaper) {
        context.delete(diaper)
        save()
    }

    // MARK: - Private

    private func acceptNursingTap() -> Date? {
        let now = clock.now()
        if let last = Self.lastNursingActionAt, abs(now.timeIntervalSince(last)) < Self.doubleTapGuard {
            return nil
        }
        Self.lastNursingActionAt = now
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

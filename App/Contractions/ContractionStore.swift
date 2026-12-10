import Foundation
import NestieCore
import SwiftData

/// Mutations for the contraction timer. Views own the `@Query`; this keeps
/// write logic (session lookup, debounce, timestamps) out of the view.
@MainActor
struct ContractionStore {
    /// Taps closer together than this are treated as an accidental
    /// double-tap and ignored. Under stress, a double-tap would otherwise
    /// start and immediately stop a contraction.
    static let doubleTapGuard: TimeInterval = 0.6

    /// Last accepted toggle, shared by the in-app button and the Live
    /// Activity / Shortcuts intent so all entry points debounce together.
    private static var lastToggleAt: Date?

    let context: ModelContext
    let clock: AppClock

    enum ToggleResult: Equatable { case started, stopped, ignored }

    /// Starts a contraction, or stops the active one.
    @discardableResult
    func toggle(active: Contraction?) -> ToggleResult {
        let now = clock.now()
        if let last = Self.lastToggleAt, abs(now.timeIntervalSince(last)) < Self.doubleTapGuard {
            return .ignored
        }
        Self.lastToggleAt = now

        if let active {
            active.endedAt = now
            active.modifiedAt = now
            save()
            return .stopped
        } else {
            let contraction = Contraction(startedAt: now, session: currentSession(now: now))
            context.insert(contraction)
            save()
            return .started
        }
    }

    /// Adds a contraction that was missed while it happened.
    func addManual(startedAt: Date, endedAt: Date?) {
        let contraction = Contraction(startedAt: startedAt, endedAt: endedAt, session: currentSession(now: clock.now()))
        context.insert(contraction)
        save()
    }

    func update(_ contraction: Contraction, startedAt: Date, endedAt: Date?) {
        contraction.startedAt = startedAt
        contraction.endedAt = endedAt
        contraction.modifiedAt = clock.now()
        save()
    }

    func delete(_ contraction: Contraction) {
        context.delete(contraction)
        save()
    }

    /// Deletes every session and contraction. Contractions are deleted
    /// explicitly too, in case any are orphaned (e.g. arrived via sync
    /// without their session). Object-by-object rather than a batch delete
    /// so deletions are tracked for a future sync engine.
    /// The contraction in progress, if any (newest first if data ever has two).
    func activeContraction() -> Contraction? {
        var descriptor = FetchDescriptor<Contraction>(
            predicate: #Predicate { $0.endedAt == nil },
            sortBy: [SortDescriptor(\.startedAt, order: .reverse)]
        )
        descriptor.fetchLimit = 1
        return try? context.fetch(descriptor).first
    }

    func allSamples() -> [ContractionSample] {
        let all = (try? context.fetch(FetchDescriptor<Contraction>())) ?? []
        return all.map { ContractionSample($0) }
    }

    func clearSession() {
        do {
            for contraction in try context.fetch(FetchDescriptor<Contraction>()) {
                context.delete(contraction)
            }
            for session in try context.fetch(FetchDescriptor<LaborSession>()) {
                context.delete(session)
            }
        } catch {
            assertionFailure("Clear failed: \(error)")
        }
        save()
    }

    // MARK: - Private

    private func currentSession(now: Date) -> LaborSession {
        var descriptor = FetchDescriptor<LaborSession>(sortBy: [SortDescriptor(\.startedAt, order: .reverse)])
        descriptor.fetchLimit = 1
        if let existing = try? context.fetch(descriptor).first {
            return existing
        }
        let session = LaborSession(startedAt: now)
        context.insert(session)
        return session
    }

    private func save() {
        do {
            try context.save()
        } catch {
            assertionFailure("Save failed: \(error)")
        }
    }
}

import Foundation
import NestieCore
import SwiftData

// Current model classes. The V1-V3 copies in the sibling files are frozen
// history for the migration plan; edit these.

extension SchemaV5 {
    /// A labor episode grouping contractions. "Clear session" deletes the
    /// session, and its contractions cascade.
    @Model
    final class LaborSession {
        var id: UUID = UUID()
        var startedAt: Date = Date.now
        var createdAt: Date = Date.now
        var modifiedAt: Date = Date.now

        @Relationship(deleteRule: .cascade, inverse: \Contraction.session)
        var contractions: [Contraction]? = []

        init(startedAt: Date = .now) {
            self.id = UUID()
            self.startedAt = startedAt
            self.createdAt = startedAt
            self.modifiedAt = startedAt
        }
    }
}

extension SchemaV5 {
    @Model
    final class Contraction {
        var id: UUID = UUID()
        var startedAt: Date = Date.now
        /// `nil` while the contraction is in progress.
        var endedAt: Date?
        var note: String?
        var createdAt: Date = Date.now
        var modifiedAt: Date = Date.now
        /// Display name of the parent who logged this, set at creation.
        var loggedBy: String?

        // Inverse is declared on LaborSession.contractions.
        var session: LaborSession?

        init(startedAt: Date, endedAt: Date? = nil, session: LaborSession? = nil) {
            self.id = UUID()
            self.startedAt = startedAt
            self.endedAt = endedAt
            self.createdAt = startedAt
            self.modifiedAt = startedAt
            self.loggedBy = AuthorName.current
            self.session = session
        }
    }
}

// `duration`, `isActive` and `elapsed(at:)` come from the protocol extension.
// Duration is derived rather than stored so edits can never leave it stale.
extension SchemaV5.Contraction: ContractionTiming {}

extension SchemaV5 {
    /// One feed: a breastfeed (timed per side) or a bottle.
    ///
    /// Enums are stored as raw strings; use the typed accessors in the
    /// extension below. Nursing state is the four `NursingTimer` fields, so
    /// a running timer survives the app being killed.
    @Model
    final class Feed {
        var id: UUID = UUID()
        var kindRaw: String = FeedKind.breast.rawValue
        var startedAt: Date = Date.now
        /// `nil` while a nursing timer is running. Bottles are logged finished.
        var endedAt: Date?

        // Breast
        var leftSeconds: Double = 0
        var rightSeconds: Double = 0
        var activeSideRaw: String?
        var activeSideStartedAt: Date?
        var lastSideRaw: String?

        // Bottle
        var amountML: Double?
        var bottleContentRaw: String?

        var note: String?
        var createdAt: Date = Date.now
        var modifiedAt: Date = Date.now
        /// Display name of the parent who logged this, set at creation.
        var loggedBy: String?

        init(kind: FeedKind, startedAt: Date, endedAt: Date? = nil) {
            self.id = UUID()
            self.kindRaw = kind.rawValue
            self.startedAt = startedAt
            self.endedAt = endedAt
            self.createdAt = startedAt
            self.modifiedAt = startedAt
            self.loggedBy = AuthorName.current
        }
    }
}

extension SchemaV5.Feed {
    var kind: FeedKind {
        get { FeedKind(rawValue: kindRaw) ?? .breast }
        set { kindRaw = newValue.rawValue }
    }

    var bottleContent: BottleContent? {
        get { bottleContentRaw.flatMap(BottleContent.init(rawValue:)) }
        set { bottleContentRaw = newValue?.rawValue }
    }

    var nursing: NursingTimer {
        get {
            NursingTimer(
                left: leftSeconds,
                right: rightSeconds,
                activeSide: activeSideRaw.flatMap(BreastSide.init(rawValue:)),
                activeSince: activeSideStartedAt,
                lastSide: lastSideRaw.flatMap(BreastSide.init(rawValue:))
            )
        }
        set {
            leftSeconds = newValue.left
            rightSeconds = newValue.right
            activeSideRaw = newValue.activeSide?.rawValue
            activeSideStartedAt = newValue.activeSince
            lastSideRaw = newValue.lastSide?.rawValue
        }
    }

    var isActive: Bool { endedAt == nil }

    func record(at now: Date) -> FeedRecord {
        FeedRecord(
            kind: kind,
            startedAt: startedAt,
            nursing: kind == .breast ? nursing.total(at: now) : 0,
            amountML: kind == .bottle ? amountML : nil
        )
    }
}

extension SchemaV5 {
    @Model
    final class Diaper {
        var id: UUID = UUID()
        var kindRaw: String = DiaperKind.wet.rawValue
        var changedAt: Date = Date.now
        var note: String?
        var createdAt: Date = Date.now
        var modifiedAt: Date = Date.now
        /// Display name of the parent who logged this, set at creation.
        var loggedBy: String?

        init(kind: DiaperKind, changedAt: Date) {
            self.id = UUID()
            self.kindRaw = kind.rawValue
            self.changedAt = changedAt
            self.createdAt = changedAt
            self.modifiedAt = changedAt
            self.loggedBy = AuthorName.current
        }
    }
}

extension SchemaV5.Diaper {
    var kind: DiaperKind {
        get { DiaperKind(rawValue: kindRaw) ?? .wet }
        set { kindRaw = newValue.rawValue }
    }

    var record: DiaperRecord { DiaperRecord(kind: kind, changedAt: changedAt) }
}

extension SchemaV5 {
    /// One sleep, night or nap. A running sleep has no `endedAt`; elapsed
    /// time is always derived from `startedAt`, so it survives the app being
    /// killed.
    @Model
    final class Sleep {
        var id: UUID = UUID()
        var kindRaw: String = SleepKind.nap.rawValue
        var startedAt: Date = Date.now
        /// `nil` while the baby is asleep.
        var endedAt: Date?
        var note: String?
        var createdAt: Date = Date.now
        var modifiedAt: Date = Date.now
        /// Display name of the parent who logged this, set at creation.
        var loggedBy: String?

        init(kind: SleepKind, startedAt: Date, endedAt: Date? = nil) {
            self.id = UUID()
            self.kindRaw = kind.rawValue
            self.startedAt = startedAt
            self.endedAt = endedAt
            self.createdAt = startedAt
            self.modifiedAt = startedAt
            self.loggedBy = AuthorName.current
        }
    }
}

extension SchemaV5.Sleep {
    var kind: SleepKind {
        get { SleepKind(rawValue: kindRaw) ?? .nap }
        set { kindRaw = newValue.rawValue }
    }

    var isActive: Bool { endedAt == nil }

    var record: SleepRecord { SleepRecord(kind: kind, startedAt: startedAt, endedAt: endedAt) }
}

import Foundation
import NestieCore
import SwiftData

/// A model that travels through sync. Fields mirror stored properties
/// one-to-one under the property's own name; enums stay raw strings.
///
/// `modifiedAt` is carried separately in `SyncSnapshot`, not in the fields.
/// Device-local state never belongs here.
protocol SyncableModel: PersistentModel {
    static var syncType: String { get }
    var syncID: UUID { get }
    var modifiedAt: Date { get set }

    func syncFields() -> SyncFields
    /// Applies the fields present in `fields`. Keys that are absent are left
    /// alone (a record from another app version); `.null` clears.
    func applySyncFields(_ fields: SyncFields)
    /// A blank instance with this identity, ready for `applySyncFields`.
    static func makeForSync(id: UUID) -> Self
}

extension SyncableModel {
    var syncKey: SyncRecordKey { SyncRecordKey(type: Self.syncType, id: syncID) }

    func syncSnapshot() -> SyncSnapshot {
        SyncSnapshot(key: syncKey, modifiedAt: modifiedAt, fields: syncFields())
    }
}

// MARK: - LaborSession

extension LaborSession: SyncableModel {
    static var syncType: String { "LaborSession" }
    var syncID: UUID { id }

    func syncFields() -> SyncFields {
        [
            "startedAt": SyncValue(startedAt),
            "createdAt": SyncValue(createdAt),
        ]
    }

    func applySyncFields(_ fields: SyncFields) {
        if let value = fields.date("startedAt") { startedAt = value }
        if let value = fields.date("createdAt") { createdAt = value }
    }

    static func makeForSync(id: UUID) -> LaborSession {
        let session = LaborSession()
        session.id = id
        return session
    }
}

// MARK: - Contraction

extension Contraction: SyncableModel {
    static var syncType: String { "Contraction" }
    var syncID: UUID { id }

    /// `sessionID` is the parent's UUID as a plain field, not a CKReference.
    /// The applier links `session` once the parent row exists.
    func syncFields() -> SyncFields {
        [
            "startedAt": SyncValue(startedAt),
            "endedAt": SyncValue(endedAt),
            "note": SyncValue(note),
            "createdAt": SyncValue(createdAt),
            "loggedBy": SyncValue(loggedBy),
            "sessionID": SyncValue(session?.id.uuidString),
        ]
    }

    func applySyncFields(_ fields: SyncFields) {
        if let value = fields.date("startedAt") { startedAt = value }
        if fields.has("endedAt") { endedAt = fields.date("endedAt") }
        if fields.has("note") { note = fields.string("note") }
        if let value = fields.date("createdAt") { createdAt = value }
        if fields.has("loggedBy") { loggedBy = fields.string("loggedBy") }
    }

    static func makeForSync(id: UUID) -> Contraction {
        let contraction = Contraction(startedAt: .now)
        contraction.id = id
        return contraction
    }
}

// MARK: - Feed

extension Feed: SyncableModel {
    static var syncType: String { "Feed" }
    var syncID: UUID { id }

    func syncFields() -> SyncFields {
        [
            "kindRaw": SyncValue(kindRaw),
            "startedAt": SyncValue(startedAt),
            "endedAt": SyncValue(endedAt),
            "leftSeconds": SyncValue(leftSeconds),
            "rightSeconds": SyncValue(rightSeconds),
            "activeSideRaw": SyncValue(activeSideRaw),
            "activeSideStartedAt": SyncValue(activeSideStartedAt),
            "lastSideRaw": SyncValue(lastSideRaw),
            "amountML": SyncValue(amountML),
            "bottleContentRaw": SyncValue(bottleContentRaw),
            "note": SyncValue(note),
            "createdAt": SyncValue(createdAt),
            "loggedBy": SyncValue(loggedBy),
        ]
    }

    func applySyncFields(_ fields: SyncFields) {
        if let value = fields.string("kindRaw") { kindRaw = value }
        if let value = fields.date("startedAt") { startedAt = value }
        if fields.has("endedAt") { endedAt = fields.date("endedAt") }
        if let value = fields.double("leftSeconds") { leftSeconds = value }
        if let value = fields.double("rightSeconds") { rightSeconds = value }
        if fields.has("activeSideRaw") { activeSideRaw = fields.string("activeSideRaw") }
        if fields.has("activeSideStartedAt") { activeSideStartedAt = fields.date("activeSideStartedAt") }
        if fields.has("lastSideRaw") { lastSideRaw = fields.string("lastSideRaw") }
        if fields.has("amountML") { amountML = fields.double("amountML") }
        if fields.has("bottleContentRaw") { bottleContentRaw = fields.string("bottleContentRaw") }
        if fields.has("note") { note = fields.string("note") }
        if let value = fields.date("createdAt") { createdAt = value }
        if fields.has("loggedBy") { loggedBy = fields.string("loggedBy") }
    }

    static func makeForSync(id: UUID) -> Feed {
        let feed = Feed(kind: .breast, startedAt: .now)
        feed.id = id
        return feed
    }
}

// MARK: - Diaper

extension Diaper: SyncableModel {
    static var syncType: String { "Diaper" }
    var syncID: UUID { id }

    func syncFields() -> SyncFields {
        [
            "kindRaw": SyncValue(kindRaw),
            "changedAt": SyncValue(changedAt),
            "note": SyncValue(note),
            "createdAt": SyncValue(createdAt),
            "loggedBy": SyncValue(loggedBy),
        ]
    }

    func applySyncFields(_ fields: SyncFields) {
        if let value = fields.string("kindRaw") { kindRaw = value }
        if let value = fields.date("changedAt") { changedAt = value }
        if fields.has("note") { note = fields.string("note") }
        if let value = fields.date("createdAt") { createdAt = value }
        if fields.has("loggedBy") { loggedBy = fields.string("loggedBy") }
    }

    static func makeForSync(id: UUID) -> Diaper {
        let diaper = Diaper(kind: .wet, changedAt: .now)
        diaper.id = id
        return diaper
    }
}

// MARK: - Sleep

extension Sleep: SyncableModel {
    static var syncType: String { "Sleep" }
    var syncID: UUID { id }

    func syncFields() -> SyncFields {
        [
            "kindRaw": SyncValue(kindRaw),
            "startedAt": SyncValue(startedAt),
            "endedAt": SyncValue(endedAt),
            "note": SyncValue(note),
            "createdAt": SyncValue(createdAt),
            "loggedBy": SyncValue(loggedBy),
        ]
    }

    func applySyncFields(_ fields: SyncFields) {
        if let value = fields.string("kindRaw") { kindRaw = value }
        if let value = fields.date("startedAt") { startedAt = value }
        if fields.has("endedAt") { endedAt = fields.date("endedAt") }
        if fields.has("note") { note = fields.string("note") }
        if let value = fields.date("createdAt") { createdAt = value }
        if fields.has("loggedBy") { loggedBy = fields.string("loggedBy") }
    }

    static func makeForSync(id: UUID) -> Sleep {
        let sleep = Sleep(kind: .nap, startedAt: .now)
        sleep.id = id
        return sleep
    }
}

// MARK: - Registry

enum SyncRegistry {
    /// Fields each type carries, taken from a throwaway instance so the
    /// list can never drift from `syncFields()`.
    static func knownKeys(for type: String) -> Set<String> {
        switch type {
        case LaborSession.syncType: LaborSession.syncKeys
        case Contraction.syncType: Contraction.syncKeys
        case Feed.syncType: Feed.syncKeys
        case Diaper.syncType: Diaper.syncKeys
        case Sleep.syncType: Sleep.syncKeys
        default: []
        }
    }
}

extension SyncableModel {
    static var syncKeys: Set<String> { Set(makeForSync(id: UUID()).syncFields().keys) }
}

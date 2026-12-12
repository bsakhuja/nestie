import Foundation
import NestieCore
import SwiftData

/// What the server is known to have, per record, plus the CKSyncEngine
/// state. Lives in its own store, outside the app's migration plan and
/// never mirrored by CloudKit. Reset it together with the main store.
@Model
final class SyncLedgerEntry {
    @Attribute(.unique) var recordName: String = ""
    /// 0 = private database, 1 = shared database.
    var scopeRaw: Int = 0
    var zoneName: String = ""
    var zoneOwnerName: String = ""
    /// Archived `CKRecord` system fields (change tag).
    var systemFields: Data?
    /// `modifiedAt` as of the last upload or remote apply.
    var lastSyncedModifiedAt: Date = Date.distantPast
    /// A contraction's session id, kept so the link can be made once the
    /// session row exists locally.
    var parentID: String?

    init(recordName: String) {
        self.recordName = recordName
    }
}

/// Serialized `CKSyncEngine.State`. At most one row.
@Model
final class SyncEngineStateRecord {
    var data: Data?

    init(data: Data? = nil) {
        self.data = data
    }
}

extension ModelContainer {
    /// Separate store file ("NestieSync"), no versioning yet: if this schema
    /// changes, add a migration plan before shipping, or rebuild from a
    /// full fetch (the ledger can always be reconstructed from the server).
    static func nestieSync(inMemory: Bool = false) throws -> ModelContainer {
        let schema = Schema([SyncLedgerEntry.self, SyncEngineStateRecord.self])
        let configuration = ModelConfiguration(
            "NestieSync",
            schema: schema,
            isStoredInMemoryOnly: inMemory,
            cloudKitDatabase: .none
        )
        return try ModelContainer(for: schema, configurations: [configuration])
    }
}

@ModelActor
actor SyncLedger {
    /// `modifiedAt` per known record, for `SyncPlanner.plan`.
    func syncedDates() -> [SyncRecordKey: Date] {
        var result: [SyncRecordKey: Date] = [:]
        for entry in entries() {
            if let key = SyncRecordKey(recordName: entry.recordName) {
                result[key] = entry.lastSyncedModifiedAt
            }
        }
        return result
    }

    /// Archived system fields for building the next upload of `key`.
    func systemFields(for key: SyncRecordKey) -> Data? {
        fetch(key)?.systemFields
    }

    /// contraction id -> session id, for linking after a remote apply.
    func parentLinks() -> [UUID: UUID] {
        var result: [UUID: UUID] = [:]
        for entry in entries() {
            if let key = SyncRecordKey(recordName: entry.recordName),
               key.type == Contraction.syncType,
               let parent = entry.parentID.flatMap(UUID.init(uuidString:)) {
                result[key.id] = parent
            }
        }
        return result
    }

    func recordSynced(
        _ key: SyncRecordKey,
        modifiedAt: Date,
        scopeRaw: Int,
        zoneName: String,
        zoneOwnerName: String,
        systemFields: Data?,
        parentID: String?
    ) {
        let entry = fetchOrCreate(key)
        entry.lastSyncedModifiedAt = modifiedAt
        entry.scopeRaw = scopeRaw
        entry.zoneName = zoneName
        entry.zoneOwnerName = zoneOwnerName
        entry.systemFields = systemFields
        entry.parentID = parentID
        try? modelContext.save()
    }

    /// Takes the server's newest change tag without claiming the content is
    /// synced (the local copy won a conflict and still has to upload).
    func updateSystemFields(_ key: SyncRecordKey, systemFields: Data, parentID: String?) {
        let entry = fetchOrCreate(key)
        entry.systemFields = systemFields
        if let parentID { entry.parentID = parentID }
        try? modelContext.save()
    }

    func remove(_ key: SyncRecordKey) {
        if let entry = fetch(key) {
            modelContext.delete(entry)
            try? modelContext.save()
        }
    }

    func removeAll() {
        try? modelContext.delete(model: SyncLedgerEntry.self)
        try? modelContext.delete(model: SyncEngineStateRecord.self)
        try? modelContext.save()
    }

    func engineState() -> Data? {
        (try? modelContext.fetch(FetchDescriptor<SyncEngineStateRecord>()))?.first?.data
    }

    func setEngineState(_ data: Data?) {
        if let existing = (try? modelContext.fetch(FetchDescriptor<SyncEngineStateRecord>()))?.first {
            existing.data = data
        } else {
            modelContext.insert(SyncEngineStateRecord(data: data))
        }
        try? modelContext.save()
    }

    // MARK: - Private

    private func entries() -> [SyncLedgerEntry] {
        (try? modelContext.fetch(FetchDescriptor<SyncLedgerEntry>())) ?? []
    }

    private func fetch(_ key: SyncRecordKey) -> SyncLedgerEntry? {
        let name = key.recordName
        var descriptor = FetchDescriptor<SyncLedgerEntry>(predicate: #Predicate { $0.recordName == name })
        descriptor.fetchLimit = 1
        return try? modelContext.fetch(descriptor).first
    }

    /// New entries start at `distantPast`, so the planner still uploads a
    /// record whose ledger row exists only for its change tag.
    private func fetchOrCreate(_ key: SyncRecordKey) -> SyncLedgerEntry {
        if let existing = fetch(key) { return existing }
        let created = SyncLedgerEntry(recordName: key.recordName)
        modelContext.insert(created)
        return created
    }
}

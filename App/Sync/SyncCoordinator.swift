import CloudKit
import Foundation
import NestieCore
import OSLog
import SwiftData

/// Bridges the SwiftData store and CloudKit through `CKSyncEngine`. One
/// instance per device: the owner syncs their private database, a partner
/// syncs the shared database (Apple: one engine per database).
///
/// Flow: a debounced diff of store versus ledger (`SyncPlanner`) feeds the
/// engine's pending changes; fetched records are merged with `SyncMerge`
/// through `SyncLocalStore`. `CKRecord` values stay inside this actor.
actor SyncCoordinator: CKSyncEngineDelegate {
    private let log = Logger(subsystem: "com.bsakhuja.nestie", category: "sync")
    private let local: SyncLocalStore
    private let ledger: SyncLedger
    private let role: SyncRole
    private let zoneID: CKRecordZone.ID
    /// Called when the shared zone disappears (owner stopped sharing).
    private let onSharingEnded: @Sendable () async -> Void
    private let onStatus: @Sendable (SyncState) async -> Void
    private var engine: CKSyncEngine?
    private var saveObserver: NSObjectProtocol?
    private var reconcileTask: Task<Void, Never>?

    init(
        role: SyncRole,
        zoneID: CKRecordZone.ID,
        localContainer: ModelContainer,
        ledgerContainer: ModelContainer,
        onSharingEnded: @escaping @Sendable () async -> Void = {},
        onStatus: @escaping @Sendable (SyncState) async -> Void = { _ in }
    ) {
        self.role = role
        self.zoneID = zoneID
        self.onSharingEnded = onSharingEnded
        self.onStatus = onStatus
        self.local = SyncLocalStore(modelContainer: localContainer)
        self.ledger = SyncLedger(modelContainer: ledgerContainer)
    }

    // MARK: - Lifecycle

    func start() async {
        guard engine == nil else { return }
        let saved = await ledger.engineState()
        let serialization = saved.flatMap { try? JSONDecoder().decode(CKSyncEngine.State.Serialization.self, from: $0) }
        let container = CKContainer(identifier: SyncConfig.containerID)
        var configuration = CKSyncEngine.Configuration(
            database: role == .owner ? container.privateCloudDatabase : container.sharedCloudDatabase,
            stateSerialization: serialization,
            delegate: self
        )
        configuration.automaticallySync = true
        let engine = CKSyncEngine(configuration)
        self.engine = engine
        if role == .owner {
            engine.state.add(pendingDatabaseChanges: [.saveZone(CKRecordZone(zoneID: zoneID))])
        }

        saveObserver = NotificationCenter.default.addObserver(
            forName: ModelContext.didSave, object: nil, queue: nil
        ) { [weak self] _ in
            Task { await self?.scheduleReconcile() }
        }
        await reconcile()
    }

    func stop() async {
        if let saveObserver { NotificationCenter.default.removeObserver(saveObserver) }
        saveObserver = nil
        reconcileTask?.cancel()
        reconcileTask = nil
        await engine?.cancelOperations()
        engine = nil
    }

    /// Foreground hook and pull-to-refresh.
    func syncNow() async {
        await reconcile()
        try? await engine?.fetchChanges()
        try? await engine?.sendChanges()
    }

    // MARK: - Change detection

    private func scheduleReconcile() {
        reconcileTask?.cancel()
        reconcileTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(1))
            guard !Task.isCancelled else { return }
            await self?.reconcile()
        }
    }

    private func reconcile() async {
        guard let engine else { return }
        let plan = SyncPlanner.plan(local: await local.entries(), ledger: await ledger.syncedDates())
        if plan.suspectedWipe {
            log.warning("Local store looks wiped; withholding deletes")
        }
        var changes: [CKSyncEngine.PendingRecordZoneChange] = []
        changes += plan.saves.map { .saveRecord(RecordMapper.recordID(for: $0, zoneID: zoneID)) }
        changes += plan.deletes.map { .deleteRecord(RecordMapper.recordID(for: $0, zoneID: zoneID)) }
        if !changes.isEmpty {
            engine.state.add(pendingRecordZoneChanges: changes)
        }
    }

    // MARK: - CKSyncEngineDelegate

    func handleEvent(_ event: CKSyncEngine.Event, syncEngine: CKSyncEngine) async {
        switch event {
        case .stateUpdate(let update):
            if let data = try? JSONEncoder().encode(update.stateSerialization) {
                await ledger.setEngineState(data)
            }
        case .accountChange(let change):
            await handleAccountChange(change)
        case .fetchedDatabaseChanges(let changes):
            guard changes.deletions.contains(where: { $0.zoneID == zoneID }) else { break }
            if role == .owner {
                // The zone was deleted (iCloud storage reset): keep local data,
                // forget what the server had, and let the next diff re-upload.
                await ledger.removeAll()
                syncEngine.state.add(pendingDatabaseChanges: [.saveZone(CKRecordZone(zoneID: zoneID))])
                await reconcile()
            } else {
                // The owner stopped sharing. Local data stays on this device.
                await onSharingEnded()
            }
        case .fetchedRecordZoneChanges(let changes):
            await handleFetched(changes)
        case .sentRecordZoneChanges(let sent):
            await handleSent(sent, syncEngine: syncEngine)
        case .willFetchChanges, .willSendChanges:
            await onStatus(.syncing)
        case .didFetchChanges, .didSendChanges:
            await onStatus(.upToDate(Date()))
        default:
            break
        }
    }

    func nextRecordZoneChangeBatch(
        _ context: CKSyncEngine.SendChangesContext,
        syncEngine: CKSyncEngine
    ) async -> CKSyncEngine.RecordZoneChangeBatch? {
        let scope = context.options.scope
        let pending = syncEngine.state.pendingRecordZoneChanges.filter { scope.contains($0) }
        guard !pending.isEmpty else { return nil }

        // The record provider is synchronous, so build the records first.
        var records: [CKRecord.ID: CKRecord] = [:]
        var vanished: [CKSyncEngine.PendingRecordZoneChange] = []
        for change in pending {
            guard case .saveRecord(let recordID) = change,
                  let key = SyncRecordKey(recordName: recordID.recordName) else { continue }
            if let snapshot = await local.snapshot(for: key) {
                let fields = await ledger.systemFields(for: key)
                records[recordID] = RecordMapper.record(from: snapshot, systemFields: fields, zoneID: zoneID)
            } else {
                vanished.append(change) // deleted locally since it was queued
            }
        }
        if !vanished.isEmpty {
            syncEngine.state.remove(pendingRecordZoneChanges: vanished)
        }
        let provider = records
        return await CKSyncEngine.RecordZoneChangeBatch(pendingChanges: pending) { provider[$0] }
    }

    // MARK: - Fetched

    private func handleFetched(_ changes: CKSyncEngine.Event.FetchedRecordZoneChanges) async {
        var snapshots: [SyncSnapshot] = []
        var records: [SyncRecordKey: CKRecord] = [:]
        for modification in changes.modifications {
            guard let snapshot = RecordMapper.snapshot(from: modification.record) else { continue }
            snapshots.append(snapshot)
            records[snapshot.key] = modification.record
        }
        let deletedKeys = changes.deletions.compactMap { SyncRecordKey(recordName: $0.recordID.recordName) }

        await ingest(snapshots, records: records)
        if !deletedKeys.isEmpty {
            await local.delete(deletedKeys)
            for key in deletedKeys { await ledger.remove(key) }
        }
        await local.linkSessions(await ledger.parentLinks())
    }

    /// Merges server versions into the store and updates the ledger.
    /// Returns the keys whose local copy won (they must upload again).
    @discardableResult
    private func ingest(_ snapshots: [SyncSnapshot], records: [SyncRecordKey: CKRecord]) async -> [SyncRecordKey] {
        guard !snapshots.isEmpty else { return [] }
        let applied = await local.apply(snapshots, now: .now)
        var localWon: [SyncRecordKey] = []
        for result in applied {
            guard let record = records[result.key], let snapshot = snapshots.first(where: { $0.key == result.key }) else { continue }
            let archive = RecordMapper.archive(record)
            let parent = record["sessionID"] as? String
            if result.tookRemote {
                await ledger.recordSynced(
                    result.key,
                    modifiedAt: snapshot.modifiedAt,
                    scopeRaw: role == .owner ? 0 : 1,
                    zoneName: record.recordID.zoneID.zoneName,
                    zoneOwnerName: record.recordID.zoneID.ownerName,
                    systemFields: archive,
                    parentID: parent
                )
            } else {
                await ledger.updateSystemFields(result.key, systemFields: archive, parentID: parent)
                localWon.append(result.key)
            }
        }
        return localWon
    }

    // MARK: - Sent

    private func handleSent(_ sent: CKSyncEngine.Event.SentRecordZoneChanges, syncEngine: CKSyncEngine) async {
        for record in sent.savedRecords {
            guard let key = SyncRecordKey(recordName: record.recordID.recordName) else { continue }
            await ledger.recordSynced(
                key,
                modifiedAt: (record[RecordMapper.modifiedAtKey] as? Date) ?? .now,
                scopeRaw: role == .owner ? 0 : 1,
                zoneName: record.recordID.zoneID.zoneName,
                zoneOwnerName: record.recordID.zoneID.ownerName,
                systemFields: RecordMapper.archive(record),
                parentID: record["sessionID"] as? String
            )
        }
        for recordID in sent.deletedRecordIDs {
            if let key = SyncRecordKey(recordName: recordID.recordName) { await ledger.remove(key) }
        }
        for (recordID, error) in sent.failedRecordDeletes where error.code == .unknownItem {
            if let key = SyncRecordKey(recordName: recordID.recordName) { await ledger.remove(key) }
        }
        for failure in sent.failedRecordSaves {
            await handleSaveFailure(failure, syncEngine: syncEngine)
        }
        await local.linkSessions(await ledger.parentLinks())
    }

    private func handleSaveFailure(_ failure: CKSyncEngine.Event.SentRecordZoneChanges.FailedRecordSave, syncEngine: CKSyncEngine) async {
        let recordID = failure.record.recordID
        switch failure.error.code {
        case .serverRecordChanged:
            guard let server = failure.error.serverRecord,
                  let snapshot = RecordMapper.snapshot(from: server),
                  let key = SyncRecordKey(recordName: recordID.recordName) else { return }
            let localWon = await ingest([snapshot], records: [key: server])
            if localWon.contains(key) {
                // Retry with the server's change tag now in the ledger.
                syncEngine.state.add(pendingRecordZoneChanges: [.saveRecord(recordID)])
            } else {
                syncEngine.state.remove(pendingRecordZoneChanges: [.saveRecord(recordID)])
            }
        case .zoneNotFound:
            if role == .owner {
                syncEngine.state.add(pendingDatabaseChanges: [.saveZone(CKRecordZone(zoneID: recordID.zoneID))])
                syncEngine.state.add(pendingRecordZoneChanges: [.saveRecord(recordID)])
            } else {
                await onSharingEnded()
            }
        case .unknownItem:
            syncEngine.state.remove(pendingRecordZoneChanges: [.saveRecord(recordID)])
        default:
            log.error("Save failed for \(recordID.recordName, privacy: .public): \(failure.error.localizedDescription, privacy: .public)")
            await onStatus(.error(failure.error.localizedDescription))
        }
    }

    // MARK: - Account

    private func handleAccountChange(_ change: CKSyncEngine.Event.AccountChange) async {
        switch change.changeType {
        case .signIn:
            break
        case .signOut, .switchAccounts:
            // Keep local data. Forget the old account's server state; the
            // next diff uploads everything to whichever account is current.
            await ledger.removeAll()
            await stop()
            await start()
        @unknown default:
            break
        }
    }
}

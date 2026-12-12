import Foundation
import NestieCore
import SwiftData

struct AppliedRemote: Sendable {
    var key: SyncRecordKey
    /// False when the local copy won the merge and stays as it is.
    var tookRemote: Bool
}

/// All access to the main store from the sync engine, off the main actor.
/// Remote changes are merged here with the rules in `SyncMerge`.
@ModelActor
actor SyncLocalStore {
    func entries() -> [SyncLocalEntry] {
        var result: [SyncLocalEntry] = []
        result += list(LaborSession.self)
        result += list(Contraction.self)
        result += list(Feed.self)
        result += list(Diaper.self)
        result += list(Sleep.self)
        return result
    }

    func snapshot(for key: SyncRecordKey) -> SyncSnapshot? {
        switch key.type {
        case LaborSession.syncType: find(LaborSession.self, key.id)?.syncSnapshot()
        case Contraction.syncType: find(Contraction.self, key.id)?.syncSnapshot()
        case Feed.syncType: find(Feed.self, key.id)?.syncSnapshot()
        case Diaper.syncType: find(Diaper.self, key.id)?.syncSnapshot()
        case Sleep.syncType: find(Sleep.self, key.id)?.syncSnapshot()
        default: nil
        }
    }

    /// Merges remote snapshots into the store. Sessions go first so
    /// contractions can link to them in the same pass.
    func apply(_ remote: [SyncSnapshot], now: Date) -> [AppliedRemote] {
        var results: [AppliedRemote] = []
        results += merge(LaborSession.self, remote, now)
        results += merge(Contraction.self, remote, now)
        results += merge(Feed.self, remote, now)
        results += merge(Diaper.self, remote, now)
        results += merge(Sleep.self, remote, now)
        save()
        return results
    }

    func delete(_ keys: [SyncRecordKey]) {
        for key in keys {
            switch key.type {
            case LaborSession.syncType: remove(LaborSession.self, key.id)
            case Contraction.syncType: remove(Contraction.self, key.id)
            case Feed.syncType: remove(Feed.self, key.id)
            case Diaper.syncType: remove(Diaper.self, key.id)
            case Sleep.syncType: remove(Sleep.self, key.id)
            default: break
            }
        }
        save()
    }

    /// Stamps `loggedBy` on entries that have none and bumps `modifiedAt`, so
    /// the change uploads. Returns how many rows changed.
    @discardableResult
    func stampMissingAuthor(_ name: String, now: Date) -> Int {
        var count = 0
        count += stamp(Contraction.self, name, now) { $0.loggedBy == nil } set: { $0.loggedBy = name }
        count += stamp(Feed.self, name, now) { $0.loggedBy == nil } set: { $0.loggedBy = name }
        count += stamp(Diaper.self, name, now) { $0.loggedBy == nil } set: { $0.loggedBy = name }
        count += stamp(Sleep.self, name, now) { $0.loggedBy == nil } set: { $0.loggedBy = name }
        if count > 0 { save() }
        return count
    }

    private func stamp<M: SyncableModel>(
        _ type: M.Type, _ name: String, _ now: Date,
        where missing: (M) -> Bool, set: (M) -> Void
    ) -> Int {
        var count = 0
        for model in all(type) where missing(model) {
            set(model)
            model.modifiedAt = now
            count += 1
        }
        return count
    }

    /// Deletes every synced row (joining a partner's data with "replace").
    func deleteAll() {
        for model in all(Contraction.self) { modelContext.delete(model) }
        for model in all(LaborSession.self) { modelContext.delete(model) }
        for model in all(Feed.self) { modelContext.delete(model) }
        for model in all(Diaper.self) { modelContext.delete(model) }
        for model in all(Sleep.self) { modelContext.delete(model) }
        save()
    }

    /// Links contractions that have no session yet. `parents` maps a
    /// contraction id to its session id (from the ledger).
    func linkSessions(_ parents: [UUID: UUID]) {
        guard !parents.isEmpty else { return }
        let sessions = Dictionary(all(LaborSession.self).map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        for contraction in all(Contraction.self) where contraction.session == nil {
            if let sessionID = parents[contraction.id], let session = sessions[sessionID] {
                contraction.session = session
            }
        }
        save()
    }

    // MARK: - Private

    private func all<M: SyncableModel>(_ type: M.Type) -> [M] {
        (try? modelContext.fetch(FetchDescriptor<M>())) ?? []
    }

    private func list<M: SyncableModel>(_ type: M.Type) -> [SyncLocalEntry] {
        all(type).map { SyncLocalEntry(key: $0.syncKey, modifiedAt: $0.modifiedAt) }
    }

    private func find<M: SyncableModel>(_ type: M.Type, _ id: UUID) -> M? {
        all(type).first { $0.syncID == id }
    }

    private func remove<M: SyncableModel>(_ type: M.Type, _ id: UUID) {
        if let model = find(type, id) { modelContext.delete(model) }
    }

    private func merge<M: SyncableModel>(_ type: M.Type, _ remote: [SyncSnapshot], _ now: Date) -> [AppliedRemote] {
        let mine = remote.filter { $0.key.type == M.syncType }
        guard !mine.isEmpty else { return [] }
        let existing = Dictionary(all(type).map { ($0.syncID, $0) }, uniquingKeysWith: { first, _ in first })
        var results: [AppliedRemote] = []
        for snapshot in mine {
            if let model = existing[snapshot.key.id] {
                let winner = SyncMerge.resolve(local: model.syncSnapshot(), remote: snapshot, now: now)
                if winner == .remote {
                    model.applySyncFields(snapshot.fields)
                    model.modifiedAt = snapshot.modifiedAt
                }
                results.append(AppliedRemote(key: snapshot.key, tookRemote: winner == .remote))
            } else {
                let model = M.makeForSync(id: snapshot.key.id)
                model.applySyncFields(snapshot.fields)
                model.modifiedAt = snapshot.modifiedAt
                modelContext.insert(model)
                results.append(AppliedRemote(key: snapshot.key, tookRemote: true))
            }
        }
        return results
    }

    private func save() {
        do {
            try modelContext.save()
        } catch {
            assertionFailure("Sync save failed: \(error)")
        }
    }
}

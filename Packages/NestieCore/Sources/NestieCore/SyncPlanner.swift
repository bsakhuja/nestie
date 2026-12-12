import Foundation

/// What the local store holds for one record, as far as change detection
/// cares.
public struct SyncLocalEntry: Hashable, Sendable {
    public var key: SyncRecordKey
    public var modifiedAt: Date

    public init(key: SyncRecordKey, modifiedAt: Date) {
        self.key = key
        self.modifiedAt = modifiedAt
    }
}

/// Output of the diff between the local store and the sync ledger.
public struct SyncPlan: Equatable, Sendable {
    /// Records to upload: new, or edited since the last sync.
    public var saves: [SyncRecordKey]
    /// Records the ledger knows but the local store no longer has.
    public var deletes: [SyncRecordKey]
    /// The local store looks wiped while the ledger is not. Deletes are
    /// withheld (it is a local reset to repair by refetching, not a
    /// decision to delete the partner's data).
    public var suspectedWipe: Bool

    public init(saves: [SyncRecordKey] = [], deletes: [SyncRecordKey] = [], suspectedWipe: Bool = false) {
        self.saves = saves
        self.deletes = deletes
        self.suspectedWipe = suspectedWipe
    }

    public var isEmpty: Bool { saves.isEmpty && deletes.isEmpty }
}

/// Ledger-and-diff change detection (see the partner sync design): no hooks
/// into SwiftData, so every write path, including the intent handler and
/// `clearSession`, is covered.
public enum SyncPlanner {
    /// An empty local store against at least this many ledger entries is
    /// treated as a wipe, not as "the user deleted everything".
    public static let wipeThreshold = 10

    /// - Parameters:
    ///   - local: every synced row currently in the store.
    ///   - ledger: `modifiedAt` as of the last sync (upload or remote apply)
    ///     for every record the server is known to have.
    public static func plan(local: [SyncLocalEntry], ledger: [SyncRecordKey: Date]) -> SyncPlan {
        var saves: [SyncRecordKey] = []
        var seen = Set<SyncRecordKey>()
        for entry in local {
            seen.insert(entry.key)
            if let synced = ledger[entry.key] {
                if entry.modifiedAt > synced { saves.append(entry.key) }
            } else {
                saves.append(entry.key)
            }
        }
        var deletes = ledger.keys.filter { !seen.contains($0) }

        let wiped = local.isEmpty && ledger.count >= wipeThreshold
        if wiped { deletes = [] }

        return SyncPlan(saves: sorted(saves), deletes: sorted(deletes), suspectedWipe: wiped)
    }

    private static func sorted(_ keys: [SyncRecordKey]) -> [SyncRecordKey] {
        keys.sorted { $0.recordName < $1.recordName }
    }
}

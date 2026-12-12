import CloudKit
import Foundation
import Observation
import SwiftData

enum SyncState: Equatable, Sendable {
    case off
    case starting
    case syncing
    case upToDate(Date)
    case noAccount
    case error(String)
}

/// A share invitation waiting for the user's decision.
struct PendingJoin {
    var metadata: CKShare.Metadata
    var ownerName: String
}

/// Owns the coordinator for the app process and the invite / join / leave
/// flows. Sync is off until the user turns it on in Settings (or the
/// `-enableSync` launch argument is set).
@MainActor
@Observable
final class SyncService {
    static let shared = SyncService()

    private(set) var isRunning = false
    private(set) var state: SyncState = .off
    private(set) var role: SyncRole = SyncSettings.role
    /// Set by the scene delegate when an invitation link is opened.
    var pendingJoin: PendingJoin?
    var lastError: String?

    @ObservationIgnored private var coordinator: SyncCoordinator?
    @ObservationIgnored private var localContainer: ModelContainer?

    private var container: CKContainer { CKContainer(identifier: SyncConfig.containerID) }

    // MARK: - Lifecycle

    func startIfEnabled(localContainer: ModelContainer) async {
        self.localContainer = localContainer
        guard SyncSettings.isEnabled else { return }
        await start()
    }

    func setEnabled(_ enabled: Bool) async {
        UserDefaults.standard.set(enabled, forKey: SyncSettings.enabledKey)
        if enabled {
            await start()
        } else {
            await stop()
        }
    }

    func syncNow() async {
        await coordinator?.syncNow()
    }

    private func start() async {
        guard coordinator == nil, let localContainer else { return }
        state = .starting
        if let account = try? await container.accountStatus(), account != .available {
            state = .noAccount
        }
        role = SyncSettings.role
        let zoneID: CKRecordZone.ID
        switch role {
        case .owner:
            zoneID = SyncConfig.zoneID
        case .participant:
            guard let shared = SyncSettings.sharedZoneID else {
                // Marked as a participant but the share details are gone.
                SyncSettings.role = .owner
                role = .owner
                await start()
                return
            }
            zoneID = shared
        }
        do {
            let ledgerContainer = try ModelContainer.nestieSync()
            let coordinator = SyncCoordinator(
                role: role,
                zoneID: zoneID,
                localContainer: localContainer,
                ledgerContainer: ledgerContainer,
                onSharingEnded: { await SyncService.shared.sharingEnded() },
                onStatus: { newState in await SyncService.shared.setState(newState) }
            )
            self.coordinator = coordinator
            isRunning = true
            if role == .owner { await backfillAuthorIfNeeded() }
            await coordinator.start()
        } catch {
            lastError = "Sync could not open its database: \(error.localizedDescription)"
        }
    }

    private func stop() async {
        await coordinator?.stop()
        coordinator = nil
        isRunning = false
        state = .off
    }

    fileprivate func setState(_ newState: SyncState) {
        // Don't let a late event overwrite "no account" or a stopped state.
        guard isRunning, state != .noAccount else { return }
        state = newState
    }

    // MARK: - Author backfill

    private static let backfillKey = "syncAuthorBackfilled"

    /// Puts the owner's name on entries logged before it was set, once.
    /// Safe only for the owner: after joining, existing shared rows belong
    /// to the other parent.
    func backfillAuthorIfNeeded() async {
        guard SyncSettings.role == .owner,
              !UserDefaults.standard.bool(forKey: Self.backfillKey),
              let name = AuthorName.current,
              let localContainer else { return }
        await SyncLocalStore(modelContainer: localContainer).stampMissingAuthor(name, now: .now)
        UserDefaults.standard.set(true, forKey: Self.backfillKey)
    }

    // MARK: - Owner: invite

    /// Finds or creates the zone-wide share for the sharing sheet.
    func prepareShare() async throws -> CKShare {
        let database = container.privateCloudDatabase
        // Idempotent; the engine normally created the zone already.
        _ = try? await database.save(CKRecordZone(zoneID: SyncConfig.zoneID))
        let zone = try await database.recordZone(for: SyncConfig.zoneID)
        if let shareID = zone.share?.recordID,
           let existing = try await database.record(for: shareID) as? CKShare {
            return existing
        }
        let share = CKShare(recordZoneID: SyncConfig.zoneID)
        share[CKShare.SystemFieldKey.title] = "Nestie" as CKRecordValue
        share.publicPermission = .none
        guard let saved = try await database.save(share) as? CKShare else {
            throw CKError(.internalError)
        }
        return saved
    }

    func shareContainer() -> CKContainer { container }

    // MARK: - Participant: join

    /// Called by the scene delegate with an opened invitation.
    func receive(_ metadata: CKShare.Metadata) {
        let name = metadata.ownerIdentity.nameComponents
            .map { PersonNameComponentsFormatter().string(from: $0) } ?? ""
        pendingJoin = PendingJoin(metadata: metadata, ownerName: name.isEmpty ? "your partner" : name)
    }

    /// Opens an invitation from its link. Used by the debug "Join with link"
    /// button, since a Simulator can't route icloud.com links to the app.
    func receiveLink(_ url: URL) async {
        do {
            receive(try await container.shareMetadata(for: url))
        } catch {
            lastError = "That link didn't work: \(error.localizedDescription)"
        }
    }

    func cancelJoin() { pendingJoin = nil }

    /// Accepts the invitation. `replaceLocal` discards this device's entries
    /// first; otherwise they upload into the shared zone alongside the owner's.
    func confirmJoin(replaceLocal: Bool) async {
        guard let pending = pendingJoin, let localContainer else { return }
        pendingJoin = nil
        do {
            await stop()
            _ = try await container.accept(pending.metadata)
            let ledger = SyncLedger(modelContainer: try ModelContainer.nestieSync())
            await ledger.removeAll() // old ledger belongs to the private zone
            let store = SyncLocalStore(modelContainer: localContainer)
            if replaceLocal {
                await store.deleteAll()
            } else if let name = AuthorName.current {
                // These rows are this parent's own; label them before upload.
                await store.stampMissingAuthor(name, now: .now)
            }
            UserDefaults.standard.set(true, forKey: Self.backfillKey)
            SyncSettings.sharedZoneID = pending.metadata.share.recordID.zoneID
            UserDefaults.standard.set(pending.ownerName, forKey: SyncSettings.sharedOwnerDisplayKey)
            SyncSettings.role = .participant
            UserDefaults.standard.set(true, forKey: SyncSettings.enabledKey)
            await start()
        } catch {
            lastError = "Couldn't join: \(error.localizedDescription)"
            await start()
        }
    }

    /// Leaves a partner's share. Entries stay on this device.
    func leaveShared() async {
        let zoneID = SyncSettings.sharedZoneID
        await stop()
        if let zoneID {
            _ = try? await container.sharedCloudDatabase.modifyRecordZones(saving: [], deleting: [zoneID])
        }
        await resetToOwner()
    }

    /// The owner stopped sharing: keep local data, go back to owning it.
    func sharingEnded() async {
        await stop()
        await resetToOwner()
    }

    private func resetToOwner() async {
        if let ledger = try? ModelContainer.nestieSync() {
            await SyncLedger(modelContainer: ledger).removeAll()
        }
        SyncSettings.sharedZoneID = nil
        SyncSettings.role = .owner
        role = .owner
        // Left off: the user chooses whether to sync their own copy again.
        UserDefaults.standard.set(false, forKey: SyncSettings.enabledKey)
    }
}

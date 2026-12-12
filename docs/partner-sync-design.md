# Nestie partner sync: proposed design

Status: proposal, nothing implemented. Based on a read of the local checkout (SchemaV4: LaborSession, Contraction, Feed, Diaper, Sleep, BloodPressureReading). Unverified Apple API details are marked **(verify)**; there is no Swift toolchain in the cloud, so nothing here has been compiled.

## 1. Goal and constraints

Two parents, two Apple IDs, one shared dataset (contractions, feeds, diapers, sleep). Blood pressure is out of scope for now (decided 2026-12-11): it stays local-only and is not mapped, so its HealthKit fields need no special handling. Revisit later. iOS 17+, no backend, no third-party deps. SwiftData stays the local store and UI source of truth (`@Query` untouched). `cloudKitDatabase: .none` stays: SwiftData mirroring can't do CKShare (Apple DTS, May 2026).

## 2. Options

| | A. CKSyncEngine bridge (recommended) | B. Rewrite persistence on NSPersistentCloudKitContainer | C. Private-only SwiftData CloudKit |
|---|---|---|---|
| Partner sharing | Yes, zone-wide CKShare | Yes (iOS 15+ sharing API) | No (one iCloud account only) |
| Keeps SwiftData/@Query | Yes | No, rewrite 6 models + all views/stores | Yes |
| Control of conflicts | Full | Core Data merge policy only | Last-writer by Apple |
| Cost | Most new code (~1.5k lines), all additive | Largest, touches everything | Smallest, doesn't meet the goal |

Recommendation: A. It is additive: no existing model, store or view changes shape, and it is testable in NestieCore.

## 3. Topology

- One custom zone `Nestie` in the owner's private database. One zone-wide `CKShare` on it, `publicPermission = .none`, participant permission `.readWrite`.
- Two `CKSyncEngine` instances per device, one per database: the owner's device runs the private-DB engine, the partner's runs the shared-DB engine (Apple's CKSyncEngine docs: "one syncing a person's private database and another syncing their shared database"). Phase 3a builds only the private engine; the shared engine is phase 3b. The same coordinator code serves both, parameterized by database and scope.
- Local models are identical on both devices. The ledger (below) records which database scope and zone each record lives in.

## 4. Record mapping

- `recordType` = model name (`Contraction`, `Feed`, ...). `recordName` = `"<Type>.<uuid>"` using the existing `id`, so identity needs no schema change. Dedup by `id` on apply, since `id` is not unique-constrained.
- Fields mirror stored properties 1:1 (raw strings stay raw strings, so unknown future enum cases survive a version skew).
- `Contraction.session`: store `sessionID: String` (the LaborSession UUID) as a plain field, not a `CKRecord.Reference`. It avoids reference-ordering and violation errors when records arrive in separate batches; orphans resolve when the parent lands. Cascade delete is replayed locally via the SwiftData relationship, and `clearSession` already deletes contractions explicitly.
- Device-local, never synced: `BloodPressureReading` entirely, and all `@AppStorage` (`appMode`, `volumeUnit`).
- Who logged it (decided): `loggedBy: String?` on Contraction, Feed, Diaper and Sleep, the creator's display name, set once at creation and kept on edits. It needs SchemaV5 with copies of those four models (V1/V2/V3 classes are currently reused, so V5 must declare new nested types; LaborSession can stay V1). Lightweight migration (add optional attribute). Each parent enters their name at first setup (Settings, "Your name", stored in `@AppStorage`, asked when sync is turned on or an invite is accepted). Stores stamp it through a small `AuthorProvider`. Existing rows get the owner's name stamped when sync is first enabled; before that they are nil and show no label. Rows display "Logged by <name>" only when sync is on and the name differs from the viewer's.

## 5. Change tracking: ledger plus diff, no hooks

SwiftData has no delete hook, and writes come from six stores plus the Live Activity intent process path (`ContractionIntentHandler`, same container) plus `clearSession`. Rather than instrumenting each call site:

- A separate `SyncLedger` (second small store, own `ModelContainer`/file, not CloudKit-backed, not in the app's migration plan) holds per record: `(scope, zoneID, recordName, systemFields blob, lastSyncedModifiedAt)`, plus the serialized `CKSyncEngine.State`.
- `SyncCoordinator` listens to the model context save notification **(verify the userInfo shape on iOS 17; I'd debounce and ignore it, just use it as a trigger)**, then diffs: fetch `(id, modifiedAt)` for every model, compare with the ledger.
  - local row with `modifiedAt > lastSyncedModifiedAt`, or no ledger entry, becomes a pending save;
  - ledger entry with no local row becomes a pending delete.
- Data is tiny (thousands of rows), so a full id diff per save is cheap. It also runs on foreground and after remote apply, which makes it self-healing for any missed write.
- No echo: when applying a remote record, write the local row with the record's `modifiedAt` and set the ledger `lastSyncedModifiedAt` to the same value in the same step.
- Audit result: every mutating path I looked at in the Contraction, Feed and BP stores bumps `modifiedAt` already; Sleep too. Diff correctness depends on that, so it becomes a rule plus a test.
- Safety guard: if the ledger has many entries but the local store is empty (store wiped, ledger kept), don't upload mass deletes; treat as "local reset" and refetch. Ledger and store live in the same directory and reset together.

## 6. Conflicts

Server-side conflicts surface as `serverRecordChanged`. Resolution, as a pure function in NestieCore (`SyncMerge`):

1. Default: record-level last-writer-wins on `modifiedAt` (tie broken by recordName/device id, deterministic on both sides).
2. Stop wins: for `endedAt`-bearing models (Contraction, Feed, Sleep), a non-nil `endedAt` beats nil regardless of `modifiedAt`. This covers both parents pressing Stop/Wake, or one editing a note while the other stops a timer. Without it a stale "running" record can resurrect.
3. Delete beats edit (a tombstone is never undone by a concurrent edit). Simple, and matches how people expect "delete" to work.
4. Field-level merge is deliberately not built: records are small and writes by two parents to the same row within seconds are rare.

Clock skew: `modifiedAt` is a device clock. Two phones on automatic time are within seconds; acceptable. Clamp remote `modifiedAt` to `now + 5 min` so a wrong clock can't make a record permanently unbeatable.

Also relevant: two parents can each start a sleep or contraction at the same time. Contractions already tolerate two active rows ("newest first if data ever has two"). Sleep and Feed need the same tolerance audited.

## 7. Deletes

Deleting locally removes the row; the diff produces a CKSyncEngine `.deleteRecord`. Remote deletes arrive as `deletions` events and remove the local row plus the ledger entry together. No soft-delete field, no `@Query` filter changes. The ledger is the tombstone memory. Cost: a device that was offline longer than CloudKit retains change tokens (rare; the engine reports `.changeTokenExpired`) does a full refetch, and the diff then deletes nothing wrongly because ledger entries come from the refetch first.

## 8. Invite and accept flow

Owner (Settings, "Share with partner"): create `CKShare(recordZoneID:)`, title "Nestie", present `UICloudSharingController` (wrapped in `UIViewControllerRepresentable`). The share must be saved with a `CKModifyRecordsOperation` in the controller's preparation handler, then the engine picks the share up via fetched changes. **Unverified:** Apple's sample and docs I could reach don't cover CKShare with CKSyncEngine, so phase 3b starts with a spike on two devices.

Partner: needs a scene delegate for `windowScene(_:userDidAcceptCloudKitShareWith:)` (SwiftUI needs `UIApplicationDelegateAdaptor` plus a scene configuration; `CKSharingSupported = YES` in Info.plist). Accept with `CKAcceptSharesOperation`, then the shared DB starts syncing. Existing local data on the partner device: see decision 2.

Revoke and leave: the owner stops sharing (share deleted); the partner's shared-DB zone disappears. Event `.zoneDeleted` on the partner device. Decision 3 covers what happens to their local copy.

## 9. Account and environment

- Entitlements (currently empty): iCloud with CloudKit and a container `iCloud.com.bsakhuja.nestie`, push (`aps-environment`), `UIBackgroundModes: remote-notification`. Requires the paid developer account. The Live Activity intents and widget don't need the container.
- Development vs Production CloudKit schema: record types auto-create in Development; they must be deployed to Production in the CloudKit Dashboard before TestFlight/App Store. Adding fields later is additive.
- Account changes: sign-out or account switch stops sync and keeps local data (never silently delete health logs), clears the ledger; a new account starts clean with an explicit "upload existing entries" prompt.
- `Disclaimers.privacy` must change: data will live in iCloud (private DB, and shared with the person invited). Still no Nestie servers or analytics.

## 10. Code layout

- `NestieCore` (Foundation only, `swift test`): `SyncFields` (value type mapping), `SyncMerge` (resolution rules), `SyncPlanner` (local snapshot + ledger to saves/deletes), `ClockClamp`.
- `App/Sync/`: `SyncCoordinator` (owns `CKSyncEngine`, delegate), `SyncLedger`, `RecordMapper` (model to CKRecord and back), `ApplyActor` (`@ModelActor` that applies remote changes), `ShareController`, `SyncStatus` (observable: syncing, error, partner name).
- UI: Settings "Partner sync" section (invite, status, stop sharing), small sync-state indicator; no changes to the feature views.
- Threading: remote apply on a `@ModelActor` with its own context. Apple DTS (forums thread 770450) says `@Query` should pick up changes from another context, with possible bugs; if a list doesn't refresh on device, that is the first suspect. The intent handler on the main context is unaffected.

## 11. Test plan

- `swift test` in NestieCore: merge rules (LWW, stop-wins, delete-wins, tie-break, clamp), planner (new, edited, deleted, no-op, echo suppression, wiped-store guard), field round trips for every model including unknown enum raw strings.
- Coordinator against a fake `SyncTransport` protocol (in-memory server with change tags and injectable conflicts/errors): two simulated devices converging, offline edits on both, delete versus edit, duplicate delivery, partial batch failure.
- Manual on two physical devices with two Apple IDs (CloudKit shares need real accounts): invite/accept, simultaneous Start on both, stop-wins, airplane-mode edits, delete on one, leave/revoke, sign out, reinstall, large backfill (seed 5k rows).
- Dev/Prod: one TestFlight run against Production before relying on it.

## 12. Phases

1. NestieCore pieces plus tests (pure, safe).
2. Ledger, mapper, coordinator against the fake transport, single-user private sync (own two devices).
3. Entitlements, zone share, invite/accept UI.
4. Settings UI, status, revoke/leave, privacy copy, README/Notion board.

## 13. Risks

- No compiler here: expect build fixes on your side; I'll keep each phase small.
- CKSyncEngine details (shared scope in one engine, share save path) need checking against Apple's current sample before phase 3.
- Mixed-version devices: unknown fields are ignored; keep a `schemaVersion` integer field on every record so a newer app's records can be read-only handled by an older one.

## 14. Phase 3a status (private-database sync, no sharing)

Written, unbuilt: `SyncConfig`, `RecordMapper` (snapshot to CKRecord), `SyncLocalStore` (merges remote into SwiftData off the main actor), `SyncCoordinator` (the CKSyncEngine delegate), `SyncService` (starts it with the `-enableSync` launch argument). To run it you need the paid-team capabilities: iCloud with the CloudKit container `iCloud.com.bsakhuja.nestie`, Push Notifications, and the `remote-notification` background mode. The entitlements are deliberately not added to `project.yml` yet, so the current build keeps signing as it does today.

Known gaps: the wipe guard also withholds deletes if a user legitimately clears every entry while 10 or more records are synced (needs an explicit confirm path); no sync status UI; no name prompt; no existing-data backfill of `loggedBy`.

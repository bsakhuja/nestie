# Nestie

A private, on-device pregnancy and baby tracker for one family. It's native SwiftUI with no backend, analytics or third-party code.

**Status:** Today is the home tab (running timers, time since last feed, diaper and sleep, contraction card with 5-1-1, quick-log buttons; content follows the mode). Phase 1 (contraction timer), Phase 2 (feeds and diapers, separate tabs shown in After birth or Both mode) and Phase 3 (sleep and nap timer, shown in After birth or Both mode) are built, as is the History tab (month calendar with per-day markers; tap a day for its log), as is blood pressure tracking (Pregnancy or Both mode, with optional Apple Health sync).

## Run it

You need Xcode 16 or later (iOS 17+ SDK) and [XcodeGen](https://github.com/yonaskolb/XcodeGen). Install XcodeGen with `brew install xcodegen`.

```sh
git clone https://github.com/bsakhuja/nestie.git
cd nestie
xcodegen generate
open Nestie.xcodeproj
```

Pick the **Nestie** scheme and any iPhone simulator, then press Run. Simulator builds don't need a team.

The `.xcodeproj` isn't committed because `project.yml` is the source of truth. Re-run `xcodegen generate` after you pull or add files.

### Sample data

In Edit Scheme > Run > Arguments, add these:

| Argument | Effect |
|---|---|
| `-seedSampleData` | Inserts a realistic session with a contraction running |
| `-inMemoryStore` | Uses a throwaway store, so your real data isn't touched |
| `-showPlaceholderTabs` | Shows the disabled future tabs |

The SwiftUI previews in `ContractionsView.swift` cover three cases: a session in progress, the 5-1-1 pattern met, and an empty session.

### Tests

The stats, 5-1-1, formatting and export logic lives in `Packages/NestieCore`. It imports only Foundation, and its tests use Swift Testing.

```sh
cd Packages/NestieCore && swift test
```

They also run with ⌘U in Xcode through the Nestie scheme.

## Running on a device

1. In `project.yml`, set `DEVELOPMENT_TEAM` to your team ID. Change `APP_BUNDLE_ID` (default `com.bsakhuja.nestie`) if that ID is taken in your account.
2. Run `xcodegen generate`, then run on the device.

### Capabilities

- **Live Activities:** no entitlement or capability is needed. `NSSupportsLiveActivities` is already in the generated Info.plist. They work in the simulator. On a device, check Settings > Nestie > Live Activities. Updates are local (`pushType: nil`), so you don't need Push Notifications.
- **HealthKit:** blood pressure read/write. `project.yml` sets the `com.apple.developer.healthkit` entitlement and the two usage strings, so run `xcodegen generate` and let Xcode add the capability to your App ID on the first signed build. Sync is off until you turn it on in the Blood pressure tab. Test on a physical device; the simulator has no usable Health data.
- **iCloud / CloudKit:** this is deliberately **not** enabled yet. SwiftData turns on CloudKit mirroring automatically as soon as the target has a CloudKit entitlement. The store also sets `cloudKitDatabase: .none` explicitly (`ModelContainer+Nestie.swift`), so adding the capability early won't start a sync. Phase 6 will need the iCloud capability with CloudKit and a container, Background Modes > Remote notifications, and code changes (see below).

## Layout

```
project.yml                  XcodeGen spec: app, widget extension, local package
App/
  NestieApp.swift            Entry point and launch arguments
  Shell/                     Tab bar. AppTab lists every planned feature;
                             unbuilt ones have isAvailable == false
  Models/                    SwiftData schema (versioned: SchemaV1 + migration plan)
  Contractions/              Timer screen, rows, editor, CSV transferable,
                             ContractionStore (all writes)
  Support/                   AppClock (injected "now"), keep-awake,
                             Live Activity controller, preview data
Shared/                      ActivityAttributes, compiled into app and widget
Widgets/                     Live Activity / Dynamic Island UI
Packages/NestieCore/         Pure logic and tests (ContractionStats,
                             FiveOneOneRule, ContractionExport, DurationFormat)
```

## Design decisions worth knowing

- **Intervals are measured start to start.** `ContractionStats` sorts its input, so out-of-order inserts and edits are fine. It ignores starts after `now`, and contractions whose end comes before their start.
- **Summary stats.** These cover the last 60 minutes (`ContractionStats.defaultWindow`):
  - The count includes a running contraction.
  - The average duration uses finished contractions only.
  - The average interval uses only pairs where both starts are in the window.
- **5-1-1 rule.** All thresholds live in `FiveOneOneRule.standard`: 5 min apart or closer with 30 s tolerance, at least 1 min long with 10 s tolerance, held for 60 min. A streak walks back from the newest finished contraction. A gap longer than the limit (including "nothing started recently"), or a contraction that's too short, breaks it. For a different provider rule, pass something like `FiveOneOneRule(maxInterval: 240, minDuration: 60, sustainedFor: 3600)` to `ContractionsView(rule:)`.
- **The Start/Stop button sits at the bottom** so you can reach it with your thumb one-handed. Taps within 0.6 s of the previous one are ignored, because under stress a double-tap would otherwise start and immediately stop a contraction. Start and stop use different haptics. VoiceOver's Magic Tap (two-finger double-tap) also toggles.
- **Haptics fire on taps only,** not on state changes. Later, a contraction your partner logs over sync won't buzz your phone.
- **The Live Activity is derived from a snapshot of the store.** It isn't driven by the button, so edits, deletes and future sync all converge on the same state. It starts only when a contraction starts, shows "since last start" while you're resting, goes stale after 2 hours, and ends after 2 idle hours or when you clear the session.
- **Duration isn't stored.** It's derived from `startedAt` and `endedAt`, so an edit can't leave it stale.
- **"Clear session"** deletes every `LaborSession` and every `Contraction`, one object at a time rather than as a batch delete, so a future sync engine sees the deletions.

### CloudKit and two-parent sharing

Every model already follows these rules: no `.unique` attributes, every property optional or defaulted, optional relationships with the inverse declared on one side, and a stable `id: UUID` plus `modifiedAt` on each record.

**SwiftData does not support CloudKit shared databases (CKShare).** In May 2026, Apple DTS recommended using the CloudKit shared-records API directly for this. They advised against running an `NSPersistentCloudKitContainer` next to SwiftData's own, because two containers syncing one store can conflict ([forum thread](https://developer.apple.com/forums/thread/825496)). The likely Phase 6 plan is to keep SwiftData local-only and add a `CKSyncEngine` layer that maps records by `id` into a shared zone. The `id` and `modifiedAt` fields exist for that mapping.

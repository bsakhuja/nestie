# Partner sync: Production schema deploy and TestFlight checklist

Why this exists: TestFlight and App Store builds can't use the CloudKit Development environment ([Apple, Testing Your CloudKit App](https://developer.apple.com/library/archive/documentation/DataManagement/Conceptual/CloudKitQuickStart/TestingYourApp/TestingYourApp.html)). The Production environment starts empty, with no record types, until you deploy the schema.

## 1. Before archiving: check the app

- [ ] `swift test` in `Packages/NestieCore` passes.
- [ ] Debug build on a device: sync toggle on, log a feed, record shows up in the Dashboard (Development, private database, zone `Nestie`).
- [ ] Both record types you ship have been written at least once in Development, or they won't be in the schema to deploy: `LaborSession`, `Contraction`, `Feed`, `Diaper`, `Sleep`. Log one of each (start a contraction so a session exists, a feed, a diaper, a sleep).
- [ ] Every field is written at least once with a non-nil value if you want it in the schema: CloudKit creates a field's type the first time a value is saved. Fields left nil in all test records (for example `activeSideRaw`, `lastSideRaw`, `bottleContentRaw`, `note`, `loggedBy` on every type, `endedAt` on a finished record) would be missing from the deployed schema, and the first Production write containing them would then fail or create them on the fly. In Production, new fields can't be auto-created, so this matters. Log an entry with a note, a bottle with content, a nursing feed with both sides, and set your name so `loggedBy` is written.
- [ ] HealthKit is paused (entitlement removed, Health UI hidden), so nothing to check there. Revisit when it comes back.

## 2. Deploy the schema to Production

1. Open the CloudKit Dashboard for `iCloud.com.bsakhuja.nestie`.
2. Make sure the Development environment is selected, then go to Schema.
3. Check each record type has the fields above (`startedAt`, `endedAt`, `modifiedAt`, `schemaVersion`, `loggedBy` and so on).
4. Choose Deploy Schema Changes to Production and confirm. After deploying, you can't remove or retype a field in Production, only add.
5. Switch the Dashboard to Production and confirm the record types appear.

Share records (`cloudkit.share`) are system types and need no deployment.

## 3. App Store Connect and upload

1. In App Store Connect, create the app with bundle ID `com.bsakhuja.nestieapp` (the ID is registered on the paid team).
2. In Xcode, select a real-device destination (not a simulator), then Product, Archive.
3. Organizer: Distribute App, App Store Connect, Upload. Xcode signs with the production push environment on its own.
4. Wait for processing. `ITSAppUsesNonExemptEncryption` is already false, so export compliance should not prompt.
5. App Privacy answers: you operate no servers and read no user data. Check Apple's definitions before you answer "data not collected" for the iCloud and CloudKit data, and add Health data if the blood pressure Health sync ships.

## 4. TestFlight testers ([TestFlight overview](https://developer.apple.com/help/app-store-connect/test-a-beta-version/testflight-overview))

- Internal testers (up to 100) must be App Store Connect users on your team, and can test without Beta App Review.
- External testers (up to 10,000) are invited by email or public link. The first build goes through Beta App Review.
- Everyone, you included, installs the TestFlight build. The Xcode debug build uses Development and can't share data with TestFlight builds.

## 5. First Production test (alone, before inviting)

- [ ] Install from TestFlight, turn on Sync with iCloud, enter your name, log a feed.
- [ ] Dashboard, Production environment, private database, zone `Nestie`: record appears.
- [ ] Log in a second device on the same Apple ID, if you have one, and check it downloads.

## 6. Partner test

- [ ] Invite partner from Settings, Partner sync (by their Apple ID email or phone).
- [ ] Partner installs the TestFlight build, opens the link, sees the join sheet, enters a name, joins.
- [ ] Both: log on one phone, see it on the other, with "Logged by" showing the other parent's name.
- [ ] Stop on one phone a timer running on the other. The stopped state should win after sync.
- [ ] Partner taps Leave shared data. Their entries stay local; the owner stays in sync.
- [ ] Owner stops sharing. The partner's phone keeps local data and turns sync off.

## 7. Known gaps to keep an eye on

- The wipe guard withholds deletes if all entries are deleted while 10 or more records are synced. A deliberate "clear everything" needs a confirm path (not built).
- Invitation hook (scene delegate) and the shared engine's first fetch are unverified on a device.
- The Messages "could not start collaboration" error: the sheet is now presented from UIKit. If it persists on a TestFlight build, use Mail or copy-link.

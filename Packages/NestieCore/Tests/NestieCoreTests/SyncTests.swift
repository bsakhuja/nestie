import Foundation
import Testing
@testable import NestieCore

private let now = Date(timeIntervalSince1970: 1_800_000_000)
private func at(_ seconds: Double) -> Date { now.addingTimeInterval(TimeInterval(seconds)) }

private let sleepID = UUID(uuidString: "00000000-0000-0000-0000-000000000001")!
private let key = SyncRecordKey(type: "Sleep", id: sleepID)

private func snap(
    modified: Double,
    endedAt: SyncValue? = nil,
    note: String = "",
    id: UUID = sleepID
) -> SyncSnapshot {
    var fields: SyncFields = ["note": .string(note)]
    if let endedAt { fields["endedAt"] = endedAt }
    return SyncSnapshot(key: SyncRecordKey(type: "Sleep", id: id), modifiedAt: at(modified), fields: fields)
}

@Suite("SyncRecordKey")
struct SyncRecordKeyTests {
    @Test func roundTrip() {
        #expect(SyncRecordKey(recordName: key.recordName) == key)
    }

    @Test func rejectsMalformed() {
        #expect(SyncRecordKey(recordName: "Sleep") == nil)
        #expect(SyncRecordKey(recordName: "Sleep.not-a-uuid") == nil)
    }
}

@Suite("SyncMerge")
struct SyncMergeTests {
    @Test func lastWriterWins() {
        #expect(SyncMerge.resolve(local: snap(modified: 10), remote: snap(modified: 20), now: now) == .remote)
        #expect(SyncMerge.resolve(local: snap(modified: 30), remote: snap(modified: 20), now: now) == .local)
    }

    @Test func stopBeatsNewerOpenRecord() {
        let stopped = snap(modified: 10, endedAt: .date(at(5)))
        let openButNewer = snap(modified: 99, endedAt: .null)
        #expect(SyncMerge.resolve(local: stopped, remote: openButNewer, now: now) == .local)
        #expect(SyncMerge.resolve(local: openButNewer, remote: stopped, now: now) == .remote)
    }

    @Test func twoStopsFallBackToLastWriter() {
        let a = snap(modified: 10, endedAt: .date(at(5)))
        let b = snap(modified: 20, endedAt: .date(at(6)))
        #expect(SyncMerge.resolve(local: a, remote: b, now: now) == .remote)
    }

    @Test func recordsWithoutEndedAtUseLastWriter() {
        let local = SyncSnapshot(key: key, modifiedAt: at(30), fields: ["note": .string("a")])
        let remote = SyncSnapshot(key: key, modifiedAt: at(20), fields: ["note": .string("b")])
        #expect(SyncMerge.resolve(local: local, remote: remote, now: now) == .local)
    }

    @Test func futureClockIsClamped() {
        // Both are beyond the skew limit, so both clamp to the same time
        // and the tie-break decides, identically from either side.
        let farFuture = snap(modified: 100_000, note: "z")
        let alsoFuture = snap(modified: 200_000, note: "a")
        let one = SyncMerge.resolve(local: farFuture, remote: alsoFuture, now: now)
        let other = SyncMerge.resolve(local: alsoFuture, remote: farFuture, now: now)
        #expect(one == .local)
        #expect(other == .remote)
    }

    @Test func clampedLimitsFutureOnly() {
        #expect(SyncMerge.clamped(at(10), now: now) == at(10))
        #expect(SyncMerge.clamped(at(10_000), now: now) == at(300))
    }

    @Test func tieBreakAgreesOnBothDevices() {
        let a = snap(modified: 10, note: "a")
        let b = snap(modified: 10, note: "b")
        let fromA = SyncMerge.resolve(local: a, remote: b, now: now)
        let fromB = SyncMerge.resolve(local: b, remote: a, now: now)
        // Exactly one device keeps its own copy; both converge on the same record.
        #expect((fromA == .local) != (fromB == .local))
    }
}

@Suite("SyncPlanner")
struct SyncPlannerTests {
    private func entry(_ n: Int, modified: Double) -> SyncLocalEntry {
        SyncLocalEntry(key: SyncRecordKey(type: "Feed", id: uuid(n)), modifiedAt: at(modified))
    }

    private func uuid(_ n: Int) -> UUID {
        UUID(uuidString: String(format: "00000000-0000-0000-0000-%012d", n))!
    }

    private func ledgerKey(_ n: Int) -> SyncRecordKey { SyncRecordKey(type: "Feed", id: uuid(n)) }

    @Test func newRecordIsSaved() {
        let plan = SyncPlanner.plan(local: [entry(1, modified: 5)], ledger: [:])
        #expect(plan.saves == [ledgerKey(1)])
        #expect(plan.deletes.isEmpty)
    }

    @Test func unchangedRecordIsQuiet() {
        let plan = SyncPlanner.plan(local: [entry(1, modified: 5)], ledger: [ledgerKey(1): at(5)])
        #expect(plan.isEmpty)
    }

    @Test func editedRecordIsSaved() {
        let plan = SyncPlanner.plan(local: [entry(1, modified: 9)], ledger: [ledgerKey(1): at(5)])
        #expect(plan.saves == [ledgerKey(1)])
    }

    @Test func remoteAppliedRecordDoesNotEcho() {
        // Applying a remote record sets the ledger to the record's modifiedAt.
        let plan = SyncPlanner.plan(local: [entry(1, modified: 7)], ledger: [ledgerKey(1): at(7)])
        #expect(plan.isEmpty)
    }

    @Test func missingLocalRowIsDeleted() {
        let plan = SyncPlanner.plan(
            local: [entry(1, modified: 5)],
            ledger: [ledgerKey(1): at(5), ledgerKey(2): at(5)]
        )
        #expect(plan.deletes == [ledgerKey(2)])
        #expect(plan.saves.isEmpty)
        #expect(!plan.suspectedWipe)
    }

    @Test func emptyStoreWithBigLedgerIsAWipeNotADeleteAll() {
        let ledger = Dictionary(uniqueKeysWithValues: (1...SyncPlanner.wipeThreshold).map { (ledgerKey($0), at(1)) })
        let plan = SyncPlanner.plan(local: [], ledger: ledger)
        #expect(plan.suspectedWipe)
        #expect(plan.deletes.isEmpty)
    }

    @Test func smallLedgerEmptiedByUserIsDeleted() {
        let plan = SyncPlanner.plan(local: [], ledger: [ledgerKey(1): at(1), ledgerKey(2): at(1)])
        #expect(!plan.suspectedWipe)
        #expect(plan.deletes.count == 2)
    }

    @Test func outputIsDeterministic() {
        let local = [entry(3, modified: 1), entry(1, modified: 1), entry(2, modified: 1)]
        let plan = SyncPlanner.plan(local: local, ledger: [:])
        #expect(plan.saves == [ledgerKey(1), ledgerKey(2), ledgerKey(3)])
    }
}

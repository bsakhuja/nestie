import Foundation
import NestieCore
import SwiftData

/// Mutations for blood pressure readings, plus the optional Apple Health
/// mirror. Health writes are best effort: a failure leaves the local reading
/// intact and unlinked, and it is simply not in Health.
@MainActor
struct BloodPressureStore {
    /// UserDefaults / AppStorage key for "sync with Apple Health".
    static let healthSyncKey = "bloodPressureHealthSync"
    /// How far back an import reaches.
    static let importLookback: TimeInterval = TimeInterval(300 * 24 * 60 * 60)

    let context: ModelContext
    let clock: AppClock

    private var syncsWithHealth: Bool {
        HealthKitBloodPressure.isEnabledInBuild && UserDefaults.standard.bool(forKey: Self.healthSyncKey)
    }

    func add(systolic: Int, diastolic: Int, pulse: Int?, measuredAt: Date, arm: BPArm?, position: BPPosition?, note: String?) {
        let reading = BloodPressureReading(systolic: systolic, diastolic: diastolic, pulse: pulse, measuredAt: measuredAt)
        reading.arm = arm
        reading.position = position
        reading.note = note
        context.insert(reading)
        save()
        mirror(reading)
    }

    func update(_ reading: BloodPressureReading, systolic: Int, diastolic: Int, pulse: Int?, measuredAt: Date, arm: BPArm?, position: BPPosition?, note: String?) {
        let valuesChanged = reading.systolic != systolic || reading.diastolic != diastolic || reading.measuredAt != measuredAt
        reading.systolic = systolic
        reading.diastolic = diastolic
        reading.pulse = pulse
        reading.measuredAt = measuredAt
        reading.arm = arm
        reading.position = position
        reading.note = note
        reading.modifiedAt = clock.now()
        save()
        // Only samples Nestie wrote can be replaced in Health.
        if valuesChanged, reading.wroteToHealth { mirror(reading, replacing: reading.healthKitUUID) }
    }

    func delete(_ reading: BloodPressureReading) {
        let healthUUID = reading.wroteToHealth ? reading.healthKitUUID : nil
        context.delete(reading)
        save()
        if let healthUUID, syncsWithHealth {
            Task { try? await HealthKitBloodPressure.shared.delete(healthUUID: healthUUID) }
        }
    }

    /// Writes `reading` to Health when sync is on, first removing `replacing`.
    private func mirror(_ reading: BloodPressureReading, replacing old: UUID? = nil) {
        guard syncsWithHealth else { return }
        let (id, s, d, at) = (reading.id, reading.systolic, reading.diastolic, reading.measuredAt)
        Task {
            let health = HealthKitBloodPressure.shared
            if let old { try? await health.delete(healthUUID: old) }
            guard let uuid = try? await health.save(id: id, systolic: s, diastolic: d, measuredAt: at),
                  !reading.isDeleted else { return }
            reading.healthKitUUID = uuid
            reading.wroteToHealth = true
            save()
        }
    }

    /// Asks for permission, then imports. Returns how many readings were added.
    @discardableResult
    func enableHealthSync() async throws -> Int {
        try await HealthKitBloodPressure.shared.requestAuthorization()
        return try await importFromHealth()
    }

    /// Adds readings from Health that Nestie doesn't have, and writes local
    /// readings that never reached Health (e.g. logged before sync was on).
    @discardableResult
    func importFromHealth() async throws -> Int {
        let health = HealthKitBloodPressure.shared
        let since = clock.now().addingTimeInterval(-Self.importLookback)
        let samples = try await health.fetch(since: since)
        let existing = (try? context.fetch(FetchDescriptor<BloodPressureReading>())) ?? []
        let fresh = BPHealthImport.newSamples(
            from: samples,
            knownHealthUUIDs: Set(existing.compactMap(\.healthKitUUID)),
            knownReadingIDs: Set(existing.map(\.id)))
        for sample in fresh {
            let reading = BloodPressureReading(systolic: sample.systolic, diastolic: sample.diastolic, measuredAt: sample.measuredAt)
            reading.healthKitUUID = sample.healthUUID
            context.insert(reading)
        }
        // Local readings Health doesn't have a link for yet.
        if health.canWrite {
            let known = Set(samples.compactMap(\.externalID))
            for reading in existing where reading.healthKitUUID == nil && !known.contains(reading.id) {
                mirror(reading)
            }
        }
        save()
        return fresh.count
    }

    private func save() {
        do {
            try context.save()
        } catch {
            assertionFailure("Save failed: \(error)")
        }
    }
}

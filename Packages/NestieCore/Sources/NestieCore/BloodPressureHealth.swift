import Foundation

/// A blood pressure correlation read from Apple Health, reduced to values.
public struct HealthBPSample: Hashable, Sendable {
    /// The HealthKit object's UUID.
    public var healthUUID: UUID
    /// `HKMetadataKeyExternalUUID`: set to the reading's `id` on samples Nestie wrote.
    public var externalID: UUID?
    public var systolic: Int
    public var diastolic: Int
    public var measuredAt: Date

    public init(healthUUID: UUID, externalID: UUID?, systolic: Int, diastolic: Int, measuredAt: Date) {
        self.healthUUID = healthUUID
        self.externalID = externalID
        self.systolic = systolic
        self.diastolic = diastolic
        self.measuredAt = measuredAt
    }
}

public enum BPHealthImport {
    /// Samples worth inserting: not already imported, not written by Nestie
    /// (matched by external id), plausible, and unique within the batch.
    public static func newSamples(
        from samples: [HealthBPSample],
        knownHealthUUIDs: Set<UUID>,
        knownReadingIDs: Set<UUID>
    ) -> [HealthBPSample] {
        var seen = knownHealthUUIDs
        var result: [HealthBPSample] = []
        for sample in samples.sorted(by: { $0.measuredAt < $1.measuredAt }) {
            guard !seen.contains(sample.healthUUID) else { continue }
            if let external = sample.externalID, knownReadingIDs.contains(external) { continue }
            guard BPValidation.message(systolic: sample.systolic, diastolic: sample.diastolic, pulse: nil) == nil else { continue }
            seen.insert(sample.healthUUID)
            result.append(sample)
        }
        return result
    }
}

import Foundation
import HealthKit
import NestieCore

/// Apple Health access for blood pressure, kept small and UI-free so a debug
/// menu can call it directly (`requestAuthorization`, `save`, `fetch`).
///
/// Blood pressure is stored in HealthKit as a correlation of a systolic and
/// a diastolic quantity sample. Samples are immutable, so "editing" means
/// delete and save again. HealthKit only lets an app delete samples it wrote.
///
/// Read-permission note: HealthKit never reveals whether read access was
/// granted; a denied read just returns no samples.
@MainActor
final class HealthKitBloodPressure {
    static let shared = HealthKitBloodPressure()

    enum HealthError: Error { case unavailable }

    private let store = HKHealthStore()
    private let systolicType = HKQuantityType(.bloodPressureSystolic)
    private let diastolicType = HKQuantityType(.bloodPressureDiastolic)
    private let correlationType = HKCorrelationType(.bloodPressure)
    private let unit = HKUnit.millimeterOfMercury()

    /// Build-time switch. Off while HealthKit provisioning is pending: the
    /// entitlement is out of project.yml, so the Health UI is hidden and
    /// nothing touches HealthKit. To resume, `git revert` the "Pause HealthKit"
    /// commit (it removes this flag and restores the entitlement).
    static let isEnabledInBuild = false

    static var isAvailable: Bool { isEnabledInBuild && HKHealthStore.isHealthDataAvailable() }

    private var shareTypes: Set<HKSampleType> { [systolicType, diastolicType] }
    /// HealthKit throws (an uncaught NSException) if a correlation type is in
    /// the authorization sets; access to the two quantity types covers it.
    private var readTypes: Set<HKObjectType> { [systolicType, diastolicType] }

    func requestAuthorization() async throws {
        guard Self.isAvailable else { throw HealthError.unavailable }
        try await store.requestAuthorization(toShare: shareTypes, read: readTypes)
    }

    /// Whether this app may write blood pressure. (Read status is hidden by HealthKit.)
    var canWrite: Bool {
        store.authorizationStatus(for: systolicType) == .sharingAuthorized
            && store.authorizationStatus(for: diastolicType) == .sharingAuthorized
    }

    /// Writes one reading and returns the correlation's UUID. The reading's
    /// id goes in the external-UUID metadata so a later import can skip it.
    func save(id: UUID, systolic: Int, diastolic: Int, measuredAt: Date) async throws -> UUID {
        guard Self.isAvailable else { throw HealthError.unavailable }
        let metadata: [String: Any] = [HKMetadataKeyExternalUUID: id.uuidString]
        let systolicSample = HKQuantitySample(
            type: systolicType, quantity: HKQuantity(unit: unit, doubleValue: Double(systolic)),
            start: measuredAt, end: measuredAt)
        let diastolicSample = HKQuantitySample(
            type: diastolicType, quantity: HKQuantity(unit: unit, doubleValue: Double(diastolic)),
            start: measuredAt, end: measuredAt)
        let correlation = HKCorrelation(
            type: correlationType, start: measuredAt, end: measuredAt,
            objects: [systolicSample, diastolicSample], metadata: metadata)
        try await store.save(correlation)
        return correlation.uuid
    }

    /// Deletes a correlation this app wrote, with its two samples.
    func delete(healthUUID: UUID) async throws {
        guard Self.isAvailable else { throw HealthError.unavailable }
        let predicate = HKQuery.predicateForObject(with: healthUUID)
        let descriptor = HKSampleQueryDescriptor(
            predicates: [.sample(type: correlationType, predicate: predicate)], sortDescriptors: [], limit: 1)
        for case let correlation as HKCorrelation in try await descriptor.result(for: store) {
            let samples: [HKObject] = Array(correlation.objects)
            try await store.delete(correlation)
            // Deleting the correlation leaves its two samples behind.
            try? await store.delete(samples)
        }
    }

    /// Blood pressure correlations starting on or after `since`, newest first.
    func fetch(since: Date) async throws -> [HealthBPSample] {
        guard Self.isAvailable else { throw HealthError.unavailable }
        let predicate = HKQuery.predicateForSamples(withStart: since, end: nil, options: .strictStartDate)
        let descriptor = HKSampleQueryDescriptor(
            predicates: [.sample(type: correlationType, predicate: predicate)],
            sortDescriptors: [SortDescriptor(\.endDate, order: .reverse)])
        let results = try await descriptor.result(for: store)
        return results.compactMap { sample -> HealthBPSample? in
            guard
                let correlation = sample as? HKCorrelation,
                let systolic = (correlation.objects(for: systolicType).first as? HKQuantitySample),
                let diastolic = (correlation.objects(for: diastolicType).first as? HKQuantitySample)
            else { return nil }
            let external = (correlation.metadata?[HKMetadataKeyExternalUUID] as? String).flatMap(UUID.init(uuidString:))
            return HealthBPSample(
                healthUUID: correlation.uuid, externalID: external,
                systolic: Int(systolic.quantity.doubleValue(for: unit).rounded()),
                diastolic: Int(diastolic.quantity.doubleValue(for: unit).rounded()),
                measuredAt: correlation.endDate)
        }
    }
}

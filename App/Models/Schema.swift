import Foundation
import SwiftData

/// Versioned from day one so later phases add models through a migration
/// plan instead of an unversioned schema change.
///
/// CloudKit rules followed by every model here:
/// - no `@Attribute(.unique)`
/// - every stored property is optional or has a default
/// - relationships are optional, with the inverse declared on one side
/// - `id: UUID` is a stable identity for a future CKSyncEngine mapping;
///   it is not unique-constrained, so dedupe by `id` in app logic if needed
enum SchemaV1: VersionedSchema {
    static var versionIdentifier: Schema.Version { Schema.Version(1, 0, 0) }
    static var models: [any PersistentModel.Type] {
        [LaborSession.self, Contraction.self]
    }
}

/// Adds feeds and diapers. Contraction models are unchanged, so V2 lists
/// the V1 classes rather than copying them; only new or changed models get
/// a new nested type.
enum SchemaV2: VersionedSchema {
    static var versionIdentifier: Schema.Version { Schema.Version(2, 0, 0) }
    static var models: [any PersistentModel.Type] {
        [SchemaV1.LaborSession.self, SchemaV1.Contraction.self, Feed.self, Diaper.self]
    }
}

/// Adds sleeps. Existing models are unchanged, so this is another
/// lightweight (add-a-model) stage.
enum SchemaV3: VersionedSchema {
    static var versionIdentifier: Schema.Version { Schema.Version(3, 0, 0) }
    static var models: [any PersistentModel.Type] {
        [
            SchemaV1.LaborSession.self, SchemaV1.Contraction.self,
            SchemaV2.Feed.self, SchemaV2.Diaper.self,
            Sleep.self,
        ]
    }
}

/// Adds blood pressure readings. Another lightweight (add-a-model) stage.
enum SchemaV4: VersionedSchema {
    static var versionIdentifier: Schema.Version { Schema.Version(4, 0, 0) }
    static var models: [any PersistentModel.Type] {
        [
            SchemaV1.LaborSession.self, SchemaV1.Contraction.self,
            SchemaV2.Feed.self, SchemaV2.Diaper.self,
            SchemaV3.Sleep.self,
            BloodPressureReading.self,
        ]
    }
}

/// Adds `loggedBy` (which parent logged an entry) to contractions, feeds,
/// diapers and sleeps. The attribute is optional, so this is a lightweight
/// stage. LaborSession is copied too, because its inverse relationship has to
/// point at the V5 Contraction. The V1-V3 classes stay frozen in their files;
/// the live classes are in SchemaV5Models.swift. Blood pressure is unchanged
/// and is not synced.
enum SchemaV5: VersionedSchema {
    static var versionIdentifier: Schema.Version { Schema.Version(5, 0, 0) }
    static var models: [any PersistentModel.Type] {
        [
            LaborSession.self, Contraction.self,
            Feed.self, Diaper.self,
            Sleep.self,
            SchemaV4.BloodPressureReading.self,
        ]
    }
}

enum NestieMigrationPlan: SchemaMigrationPlan {
    static var schemas: [any VersionedSchema.Type] { [SchemaV1.self, SchemaV2.self, SchemaV3.self, SchemaV4.self, SchemaV5.self] }
    static var stages: [MigrationStage] {
        [
            .lightweight(fromVersion: SchemaV1.self, toVersion: SchemaV2.self),
            .lightweight(fromVersion: SchemaV2.self, toVersion: SchemaV3.self),
            .lightweight(fromVersion: SchemaV3.self, toVersion: SchemaV4.self),
            .lightweight(fromVersion: SchemaV4.self, toVersion: SchemaV5.self),
        ]
    }
}

/// Current model types. Later versions re-point these typealiases.
typealias LaborSession = SchemaV5.LaborSession
typealias Contraction = SchemaV5.Contraction
typealias Feed = SchemaV5.Feed
typealias Diaper = SchemaV5.Diaper
typealias Sleep = SchemaV5.Sleep
typealias BloodPressureReading = SchemaV4.BloodPressureReading

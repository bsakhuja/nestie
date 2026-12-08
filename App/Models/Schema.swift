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

enum NestieMigrationPlan: SchemaMigrationPlan {
    static var schemas: [any VersionedSchema.Type] { [SchemaV1.self] }
    static var stages: [MigrationStage] { [] }
}

/// Current model types. Later versions re-point these typealiases.
typealias LaborSession = SchemaV1.LaborSession
typealias Contraction = SchemaV1.Contraction

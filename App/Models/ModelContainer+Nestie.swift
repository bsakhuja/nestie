import Foundation
import SwiftData

extension ModelContainer {
    /// The app's store.
    ///
    /// `cloudKitDatabase: .none` is deliberate. SwiftData turns on CloudKit
    /// mirroring automatically as soon as the target has an iCloud/CloudKit
    /// entitlement, so adding the capability early would start syncing an
    /// unvetted schema to the private database. Flip this when sync lands.
    static func nestie(inMemory: Bool = false) throws -> ModelContainer {
        let schema = Schema(versionedSchema: SchemaV3.self)
        let configuration = ModelConfiguration(
            "Nestie",
            schema: schema,
            isStoredInMemoryOnly: inMemory,
            cloudKitDatabase: .none
        )
        return try ModelContainer(
            for: schema,
            migrationPlan: NestieMigrationPlan.self,
            configurations: [configuration]
        )
    }
}

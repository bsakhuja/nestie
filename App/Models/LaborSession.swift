import Foundation
import SwiftData

extension SchemaV1 {
    /// A labor episode grouping contractions. "Clear session" deletes the
    /// session, and its contractions cascade.
    @Model
    final class LaborSession {
        var id: UUID = UUID()
        var startedAt: Date = Date.now
        var createdAt: Date = Date.now
        var modifiedAt: Date = Date.now

        @Relationship(deleteRule: .cascade, inverse: \Contraction.session)
        var contractions: [Contraction]? = []

        init(startedAt: Date = .now) {
            self.id = UUID()
            self.startedAt = startedAt
            self.createdAt = startedAt
            self.modifiedAt = startedAt
        }
    }
}

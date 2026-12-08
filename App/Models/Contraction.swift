import Foundation
import NestieCore
import SwiftData

extension SchemaV1 {
    @Model
    final class Contraction {
        var id: UUID = UUID()
        var startedAt: Date = Date.now
        /// `nil` while the contraction is in progress.
        var endedAt: Date?
        var note: String?
        var createdAt: Date = Date.now
        var modifiedAt: Date = Date.now

        // Inverse is declared on LaborSession.contractions.
        var session: LaborSession?

        init(startedAt: Date, endedAt: Date? = nil, session: LaborSession? = nil) {
            self.id = UUID()
            self.startedAt = startedAt
            self.endedAt = endedAt
            self.createdAt = startedAt
            self.modifiedAt = startedAt
            self.session = session
        }
    }
}

// `duration`, `isActive` and `elapsed(at:)` come from the protocol extension.
// Duration is derived rather than stored so edits can never leave it stale.
extension SchemaV1.Contraction: ContractionTiming {}

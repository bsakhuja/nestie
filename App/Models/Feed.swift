import Foundation
import NestieCore
import SwiftData

extension SchemaV2 {
    /// One feed: a breastfeed (timed per side) or a bottle.
    ///
    /// Enums are stored as raw strings; use the typed accessors in the
    /// extension below. Nursing state is the four `NursingTimer` fields, so
    /// a running timer survives the app being killed.
    @Model
    final class Feed {
        var id: UUID = UUID()
        var kindRaw: String = FeedKind.breast.rawValue
        var startedAt: Date = Date.now
        /// `nil` while a nursing timer is running. Bottles are logged finished.
        var endedAt: Date?

        // Breast
        var leftSeconds: Double = 0
        var rightSeconds: Double = 0
        var activeSideRaw: String?
        var activeSideStartedAt: Date?
        var lastSideRaw: String?

        // Bottle
        var amountML: Double?
        var bottleContentRaw: String?

        var note: String?
        var createdAt: Date = Date.now
        var modifiedAt: Date = Date.now

        init(kind: FeedKind, startedAt: Date, endedAt: Date? = nil) {
            self.id = UUID()
            self.kindRaw = kind.rawValue
            self.startedAt = startedAt
            self.endedAt = endedAt
            self.createdAt = startedAt
            self.modifiedAt = startedAt
        }
    }
}

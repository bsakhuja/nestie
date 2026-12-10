import Foundation
import NestieCore
import SwiftData

extension SchemaV3 {
    /// One sleep, night or nap. A running sleep has no `endedAt`; elapsed
    /// time is always derived from `startedAt`, so it survives the app being
    /// killed.
    @Model
    final class Sleep {
        var id: UUID = UUID()
        var kindRaw: String = SleepKind.nap.rawValue
        var startedAt: Date = Date.now
        /// `nil` while the baby is asleep.
        var endedAt: Date?
        var note: String?
        var createdAt: Date = Date.now
        var modifiedAt: Date = Date.now

        init(kind: SleepKind, startedAt: Date, endedAt: Date? = nil) {
            self.id = UUID()
            self.kindRaw = kind.rawValue
            self.startedAt = startedAt
            self.endedAt = endedAt
            self.createdAt = startedAt
            self.modifiedAt = startedAt
        }
    }
}

extension SchemaV3.Sleep {
    var kind: SleepKind {
        get { SleepKind(rawValue: kindRaw) ?? .nap }
        set { kindRaw = newValue.rawValue }
    }

    var isActive: Bool { endedAt == nil }

    var record: SleepRecord { SleepRecord(kind: kind, startedAt: startedAt, endedAt: endedAt) }
}

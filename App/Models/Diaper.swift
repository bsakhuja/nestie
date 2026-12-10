import Foundation
import NestieCore
import SwiftData

extension SchemaV2 {
    @Model
    final class Diaper {
        var id: UUID = UUID()
        var kindRaw: String = DiaperKind.wet.rawValue
        var changedAt: Date = Date.now
        var note: String?
        var createdAt: Date = Date.now
        var modifiedAt: Date = Date.now

        init(kind: DiaperKind, changedAt: Date) {
            self.id = UUID()
            self.kindRaw = kind.rawValue
            self.changedAt = changedAt
            self.createdAt = changedAt
            self.modifiedAt = changedAt
        }
    }
}

extension SchemaV2.Diaper {
    var kind: DiaperKind {
        get { DiaperKind(rawValue: kindRaw) ?? .wet }
        set { kindRaw = newValue.rawValue }
    }

    var record: DiaperRecord { DiaperRecord(kind: kind, changedAt: changedAt) }
}

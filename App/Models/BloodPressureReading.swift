import Foundation
import NestieCore
import SwiftData

extension SchemaV4 {
    /// One blood pressure reading. Arm and position are stored as optional
    /// raw strings so a future case can't break decoding.
    @Model
    final class BloodPressureReading {
        var id: UUID = UUID()
        var systolic: Int = 0
        var diastolic: Int = 0
        var pulse: Int?
        var measuredAt: Date = Date.now
        var armRaw: String?
        var positionRaw: String?
        var note: String?
        /// UUID of the matching HKCorrelation in Apple Health, if any.
        var healthKitUUID: UUID?
        /// True only when Nestie wrote that sample (and can therefore delete
        /// or replace it). Imported samples belong to another source.
        var wroteToHealth: Bool = false
        var createdAt: Date = Date.now
        var modifiedAt: Date = Date.now

        init(systolic: Int, diastolic: Int, pulse: Int? = nil, measuredAt: Date) {
            self.id = UUID()
            self.systolic = systolic
            self.diastolic = diastolic
            self.pulse = pulse
            self.measuredAt = measuredAt
            self.createdAt = measuredAt
            self.modifiedAt = measuredAt
        }
    }
}

extension SchemaV4.BloodPressureReading {
    var arm: BPArm? {
        get { armRaw.flatMap(BPArm.init(rawValue:)) }
        set { armRaw = newValue?.rawValue }
    }

    var position: BPPosition? {
        get { positionRaw.flatMap(BPPosition.init(rawValue:)) }
        set { positionRaw = newValue?.rawValue }
    }

    var record: BPRecord {
        BPRecord(systolic: systolic, diastolic: diastolic, pulse: pulse, measuredAt: measuredAt)
    }
}

import CloudKit
import Foundation
import NestieCore

/// `SyncSnapshot` <-> `CKRecord`. Stays inside the coordinator: `CKRecord`
/// never crosses an actor boundary, only snapshots and archived system
/// fields do.
enum RecordMapper {
    static let modifiedAtKey = "modifiedAt"
    static let schemaVersionKey = "schemaVersion"

    static func recordID(for key: SyncRecordKey, zoneID: CKRecordZone.ID = SyncConfig.zoneID) -> CKRecord.ID {
        CKRecord.ID(recordName: key.recordName, zoneID: zoneID)
    }

    /// Builds the record to upload. `systemFields` (the archive saved after
    /// the last sync) carries the server change tag; without it the record is
    /// created fresh.
    static func record(from snapshot: SyncSnapshot, systemFields: Data?, zoneID: CKRecordZone.ID = SyncConfig.zoneID) -> CKRecord {
        let record = systemFields.flatMap(unarchive)
            ?? CKRecord(recordType: snapshot.key.type, recordID: recordID(for: snapshot.key, zoneID: zoneID))
        for (key, value) in snapshot.fields {
            switch value {
            case .string(let v): record[key] = v as CKRecordValue
            case .int(let v): record[key] = v as CKRecordValue
            case .double(let v): record[key] = v as CKRecordValue
            case .date(let v): record[key] = v as CKRecordValue
            case .bool(let v): record[key] = v as CKRecordValue
            case .null: record[key] = nil
            }
        }
        record[modifiedAtKey] = snapshot.modifiedAt as CKRecordValue
        record[schemaVersionKey] = SyncConfig.schemaVersion as CKRecordValue
        return record
    }

    /// `knownKeys` are the fields this build understands; one missing from the
    /// record reads as null (CloudKit drops nil fields).
    static func snapshot(from record: CKRecord) -> SyncSnapshot? {
        guard let key = SyncRecordKey(recordName: record.recordID.recordName),
              let modifiedAt = record[modifiedAtKey] as? Date
        else { return nil }
        var fields: SyncFields = [:]
        for name in SyncRegistry.knownKeys(for: key.type) {
            fields[name] = value(record[name])
        }
        return SyncSnapshot(key: key, modifiedAt: modifiedAt, fields: fields)
    }

    private static func value(_ raw: CKRecordValue?) -> SyncValue {
        switch raw {
        case let string as String: return .string(string)
        case let date as Date: return .date(date)
        case let number as NSNumber:
            return CFNumberIsFloatType(number) ? .double(number.doubleValue) : .int(number.intValue)
        default: return .null
        }
    }

    // MARK: - System fields

    static func archive(_ record: CKRecord) -> Data {
        let coder = NSKeyedArchiver(requiringSecureCoding: true)
        record.encodeSystemFields(with: coder)
        coder.finishEncoding()
        return coder.encodedData
    }

    static func unarchive(_ data: Data) -> CKRecord? {
        guard let coder = try? NSKeyedUnarchiver(forReadingFrom: data) else { return nil }
        coder.requiresSecureCoding = true
        defer { coder.finishDecoding() }
        return CKRecord(coder: coder)
    }
}

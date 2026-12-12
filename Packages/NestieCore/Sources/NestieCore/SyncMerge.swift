import Foundation

/// Identity of a synced record: model name plus the model's `id`.
/// `recordName` is what CloudKit sees.
public struct SyncRecordKey: Hashable, Sendable {
    public var type: String
    public var id: UUID

    public init(type: String, id: UUID) {
        self.type = type
        self.id = id
    }

    public var recordName: String { "\(type).\(id.uuidString)" }

    /// Parses `recordName`. `nil` for anything not shaped `Type.UUID`.
    public init?(recordName: String) {
        guard let dot = recordName.firstIndex(of: "."),
              let id = UUID(uuidString: String(recordName[recordName.index(after: dot)...]))
        else { return nil }
        self.type = String(recordName[..<dot])
        self.id = id
    }
}

/// A field value the sync layer can carry. Enums travel as their raw
/// strings, so a case this build doesn't know survives a round trip.
public enum SyncValue: Hashable, Sendable {
    case string(String)
    case int(Int)
    case double(Double)
    case date(Date)
    case bool(Bool)
    case null

    var isNull: Bool { self == .null }
}

public typealias SyncFields = [String: SyncValue]

/// A record's synced content at one moment (a local row, or a remote record).
public struct SyncSnapshot: Hashable, Sendable {
    public var key: SyncRecordKey
    public var modifiedAt: Date
    public var fields: SyncFields

    public init(key: SyncRecordKey, modifiedAt: Date, fields: SyncFields) {
        self.key = key
        self.modifiedAt = modifiedAt
        self.fields = fields
    }
}

public enum SyncWinner: Hashable, Sendable {
    case local
    case remote
}

/// Conflict rules from the partner sync design. Pure, so both devices
/// reach the same answer from the same two snapshots.
public enum SyncMerge {
    /// Field that marks a timed record as finished. A non-null value beats
    /// null regardless of `modifiedAt`, so a stale "still running" copy can
    /// never reopen a timer someone stopped.
    public static let endedAtField = "endedAt"

    /// A wrong clock can't make a record unbeatable: dates beyond
    /// `now + maxFutureSkew` are treated as that limit.
    public static let maxFutureSkew: TimeInterval = 5 * 60

    public static func clamped(_ date: Date, now: Date) -> Date {
        min(date, now.addingTimeInterval(maxFutureSkew))
    }

    /// Picks the winner for two versions of the same record.
    ///
    /// 1. Stop wins: one side finished (`endedAt` set), the other open.
    /// 2. Last writer wins on clamped `modifiedAt`.
    /// 3. Exact tie: the larger canonical field string wins, which is the
    ///    same answer on both devices (and irrelevant when fields match).
    public static func resolve(local: SyncSnapshot, remote: SyncSnapshot, now: Date) -> SyncWinner {
        if let localEnd = local.fields[endedAtField], let remoteEnd = remote.fields[endedAtField] {
            if !localEnd.isNull, remoteEnd.isNull { return .local }
            if localEnd.isNull, !remoteEnd.isNull { return .remote }
        }
        let localTime = clamped(local.modifiedAt, now: now)
        let remoteTime = clamped(remote.modifiedAt, now: now)
        if localTime != remoteTime { return localTime > remoteTime ? .local : .remote }
        return canonical(local.fields) >= canonical(remote.fields) ? .local : .remote
    }

    /// Deterministic text for a field set (sorted keys), used only to break ties.
    static func canonical(_ fields: SyncFields) -> String {
        fields.keys.sorted().map { "\($0)=\(String(describing: fields[$0]!))" }.joined(separator: ";")
    }
}

import Foundation

/// Optional-aware construction and typed reads for `SyncFields`, so the
/// per-model mappers stay one line per property.
extension SyncValue {
    public init(_ value: String?) { self = value.map(SyncValue.string) ?? .null }
    public init(_ value: Int?) { self = value.map(SyncValue.int) ?? .null }
    public init(_ value: Double?) { self = value.map(SyncValue.double) ?? .null }
    public init(_ value: Date?) { self = value.map(SyncValue.date) ?? .null }
    public init(_ value: Bool?) { self = value.map(SyncValue.bool) ?? .null }
}

extension Dictionary where Key == String, Value == SyncValue {
    /// Whether the key is present at all (a `.null` value counts). Mappers
    /// use this so a field missing from an older or newer record is left
    /// alone, while an explicit null clears the property.
    public func has(_ key: String) -> Bool { self[key] != nil }

    public func string(_ key: String) -> String? {
        if case .string(let value)? = self[key] { return value }
        return nil
    }

    public func int(_ key: String) -> Int? {
        if case .int(let value)? = self[key] { return value }
        return nil
    }

    /// Accepts an integer too, in case a value was stored without a fraction.
    public func double(_ key: String) -> Double? {
        switch self[key] {
        case .double(let value)?: return value
        case .int(let value)?: return Double(value)
        default: return nil
        }
    }

    public func date(_ key: String) -> Date? {
        if case .date(let value)? = self[key] { return value }
        return nil
    }

    public func bool(_ key: String) -> Bool? {
        if case .bool(let value)? = self[key] { return value }
        return nil
    }
}

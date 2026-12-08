import Foundation

/// The minimal shape the statistics need. The SwiftData `Contraction` model
/// conforms in the app target; tests use `ContractionSample`.
public protocol ContractionTiming {
    var startedAt: Date { get }
    /// `nil` while the contraction is in progress.
    var endedAt: Date? { get }
}

extension ContractionTiming {
    public var isActive: Bool { endedAt == nil }

    /// Duration of a finished contraction. `nil` while active, or if an edit
    /// left the end before the start.
    public var duration: TimeInterval? {
        guard let endedAt else { return nil }
        let value = endedAt.timeIntervalSince(startedAt)
        return value >= 0 ? value : nil
    }

    /// Elapsed time, using `now` for an active contraction.
    public func elapsed(at now: Date) -> TimeInterval {
        max(0, (endedAt ?? now).timeIntervalSince(startedAt))
    }
}

/// A value snapshot of a contraction. Sendable, so it can cross actors
/// (e.g. into a Live Activity update) where `@Model` objects can't.
public struct ContractionSample: ContractionTiming, Hashable, Sendable {
    public var startedAt: Date
    public var endedAt: Date?

    public init(startedAt: Date, endedAt: Date? = nil) {
        self.startedAt = startedAt
        self.endedAt = endedAt
    }

    public init(_ other: some ContractionTiming) {
        self.init(startedAt: other.startedAt, endedAt: other.endedAt)
    }
}

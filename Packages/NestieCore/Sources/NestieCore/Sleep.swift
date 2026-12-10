import Foundation

/// Raw values are persisted on the SwiftData model, so don't rename them.
public enum SleepKind: String, CaseIterable, Sendable, Identifiable {
    case night, nap

    public var id: Self { self }

    public var title: String {
        switch self {
        case .night: "Night"
        case .nap: "Nap"
        }
    }

    /// Row title: "Night sleep" / "Nap".
    public var rowTitle: String {
        switch self {
        case .night: "Night sleep"
        case .nap: "Nap"
        }
    }

    /// First hour (24h, local) at which a new sleep is suggested as night.
    public static let nightStartsAt = 19
    /// First hour (24h, local) at which a new sleep is suggested as a nap.
    public static let nightEndsAt = 6

    /// Suggested type for a sleep starting at `date`: night from 19:00 until
    /// 06:00, otherwise a nap. Only a default; the type is always editable.
    public static func suggested(at date: Date, calendar: Calendar = .current) -> SleepKind {
        let hour = calendar.component(.hour, from: date)
        return hour >= nightStartsAt || hour < nightEndsAt ? .night : .nap
    }
}

/// Value snapshot of one sleep for totals. `endedAt == nil` means the baby
/// is still asleep; it's counted up to `now`.
public struct SleepRecord: Hashable, Sendable {
    public var kind: SleepKind
    public var startedAt: Date
    public var endedAt: Date?

    public init(kind: SleepKind, startedAt: Date, endedAt: Date? = nil) {
        self.kind = kind
        self.startedAt = startedAt
        self.endedAt = endedAt
    }

    public var isActive: Bool { endedAt == nil }

    /// Full length, clamped at zero so a bad edit or clock change can't go
    /// negative.
    public func duration(at now: Date) -> TimeInterval {
        max(0, (endedAt ?? now).timeIntervalSince(startedAt))
    }
}

/// Totals for one calendar day.
///
/// - `total` is the sleep that falls inside the day, so a night sleep from
///   20:00 to 06:00 contributes 4 h to the first day and 6 h to the next.
///   Per-day totals therefore add up to real time slept.
/// - `naps` counts naps that started on the day.
/// - `longestStretch` is the longest single sleep that overlaps the day,
///   measured whole, so the morning after a night sleep shows the whole night.
public struct SleepDayTotals: Hashable, Sendable {
    public let total: TimeInterval
    public let naps: Int
    public let longestStretch: TimeInterval

    public init(sleeps: [SleepRecord], on day: Date, now: Date, calendar: Calendar = .current) {
        guard let interval = calendar.dateInterval(of: .day, for: day) else {
            total = 0
            naps = 0
            longestStretch = 0
            return
        }
        var total: TimeInterval = 0
        var naps = 0
        var longest: TimeInterval = 0
        for sleep in sleeps {
            let start = sleep.startedAt
            let end = sleep.endedAt ?? now
            // Skip a sleep that hasn't started yet, or lies outside the day.
            guard start <= now, end > start, start < interval.end, end > interval.start else { continue }
            total += min(end, interval.end).timeIntervalSince(max(start, interval.start))
            longest = max(longest, end.timeIntervalSince(start))
        }
        for sleep in sleeps where sleep.kind == .nap && sleep.startedAt <= now && interval.contains(sleep.startedAt) {
            naps += 1
        }
        self.total = total
        self.naps = naps
        self.longestStretch = longest
    }
}

public enum SleepHistory {
    /// The sleep in progress at `now`, if any: the latest-starting active
    /// record that has begun.
    public static func current(_ sleeps: [SleepRecord], now: Date) -> SleepRecord? {
        sleeps.filter { $0.isActive && $0.startedAt <= now }.max { $0.startedAt < $1.startedAt }
    }

    /// When the baby last woke: the latest end of a finished sleep that isn't
    /// after `now`. `nil` while a sleep is in progress, or with no history.
    public static func lastWake(_ sleeps: [SleepRecord], now: Date) -> Date? {
        guard current(sleeps, now: now) == nil else { return nil }
        return sleeps.compactMap(\.endedAt).filter { $0 <= now }.max()
    }

    /// Time awake since the last wake-up; `nil` while asleep or unknown.
    public static func awakeFor(_ sleeps: [SleepRecord], now: Date) -> TimeInterval? {
        lastWake(sleeps, now: now).map { max(0, now.timeIntervalSince($0)) }
    }
}

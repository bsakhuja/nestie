import Foundation

/// Value snapshot of a feed for totals. Sendable, unlike the `@Model`.
public struct FeedRecord: Hashable, Sendable {
    public var kind: FeedKind
    public var startedAt: Date
    /// Total nursing time; 0 for bottles.
    public var nursing: TimeInterval
    /// Bottle volume in millilitres; nil for breastfeeds or if not entered.
    public var amountML: Double?

    public init(kind: FeedKind, startedAt: Date, nursing: TimeInterval = 0, amountML: Double? = nil) {
        self.kind = kind
        self.startedAt = startedAt
        self.nursing = nursing
        self.amountML = amountML
    }
}

public struct DiaperRecord: Hashable, Sendable {
    public var kind: DiaperKind
    public var changedAt: Date

    public init(kind: DiaperKind, changedAt: Date) {
        self.kind = kind
        self.changedAt = changedAt
    }
}

/// Totals for one calendar day. A feed counts on the day it started.
/// A "wet + dirty" diaper counts once as a diaper, and once each toward
/// wet and dirty, which is how paediatricians ask for counts.
public struct DailyTotals: Hashable, Sendable {
    public let feeds: Int
    public let nursingSessions: Int
    public let nursingTime: TimeInterval
    public let bottles: Int
    public let bottleML: Double
    public let diapers: Int
    public let wet: Int
    public let dirty: Int

    public init(feeds: [FeedRecord], diapers: [DiaperRecord], on day: Date, calendar: Calendar = .current) {
        let dayFeeds = feeds.filter { calendar.isDate($0.startedAt, inSameDayAs: day) }
        let nursing = dayFeeds.filter { $0.kind == .breast }
        let bottles = dayFeeds.filter { $0.kind == .bottle }
        let dayDiapers = diapers.filter { calendar.isDate($0.changedAt, inSameDayAs: day) }

        self.feeds = dayFeeds.count
        self.nursingSessions = nursing.count
        self.nursingTime = nursing.reduce(0) { $0 + max(0, $1.nursing) }
        self.bottles = bottles.count
        self.bottleML = bottles.reduce(0) { $0 + max(0, $1.amountML ?? 0) }
        self.diapers = dayDiapers.count
        self.wet = dayDiapers.filter(\.kind.isWet).count
        self.dirty = dayDiapers.filter(\.kind.isDirty).count
    }
}

public enum FeedHistory {
    /// Start of the most recent feed that isn't after `now`. Feeds are
    /// spaced start to start, so "since last feed" counts from here.
    public static func lastFeedStart(_ feeds: [FeedRecord], now: Date) -> Date? {
        feeds.lazy.map(\.startedAt).filter { $0 <= now }.max()
    }
}

/// Items grouped by calendar day, newest day first, newest item first.
public struct DayGroup<Element> {
    public let day: Date
    public fileprivate(set) var items: [Element]
}

public enum DayGrouping {
    public static func group<Element>(
        _ items: [Element],
        calendar: Calendar = .current,
        date: (Element) -> Date
    ) -> [DayGroup<Element>] {
        let sorted = items.sorted { date($0) > date($1) }
        var groups: [DayGroup<Element>] = []
        for item in sorted {
            let day = calendar.startOfDay(for: date(item))
            if let last = groups.indices.last, groups[last].day == day {
                groups[last].items.append(item)
            } else {
                groups.append(DayGroup(day: day, items: [item]))
            }
        }
        return groups
    }
}

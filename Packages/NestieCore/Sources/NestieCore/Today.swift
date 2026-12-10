import Foundation

/// Greeting for the Today header. Deliberately plain: a baby's name or the
/// pregnancy week can be added to the header later without touching this.
public enum TodayGreeting {
    /// "Good morning" from 05:00, afternoon from 12:00, evening from 17:00.
    /// The small hours (22:00 to 05:00, when many feeds happen) get a
    /// neutral "Hello" rather than a wrong-sounding time of day.
    public static func phrase(at date: Date, calendar: Calendar = .current) -> String {
        switch calendar.component(.hour, from: date) {
        case 5..<12: "Good morning"
        case 12..<17: "Good afternoon"
        case 17..<22: "Good evening"
        default: "Hello"
        }
    }
}

/// Whether baby is asleep, and for how long either way.
public enum SleepStatus: Hashable, Sendable {
    case asleep(for: TimeInterval)
    case awake(for: TimeInterval)
    /// Nothing logged yet.
    case unknown
}

/// "Time since" figures for the Today screen, derived from value snapshots
/// so they are testable and the same wherever they are shown.
///
/// Entries dated after `now` (a clock change, or a future-dated edit) are
/// ignored rather than shown as negative times.
public struct TodayStatus: Hashable, Sendable {
    /// Time since the last feed started (feeds are spaced start to start).
    public let sinceLastFeed: TimeInterval?
    public let sinceLastDiaper: TimeInterval?
    public let sleep: SleepStatus

    public init(feeds: [FeedRecord], diapers: [DiaperRecord], sleeps: [SleepRecord], now: Date) {
        sinceLastFeed = FeedHistory.lastFeedStart(feeds, now: now).map { max(0, now.timeIntervalSince($0)) }
        sinceLastDiaper = diapers.map(\.changedAt).filter { $0 <= now }.max().map { max(0, now.timeIntervalSince($0)) }
        if let current = SleepHistory.current(sleeps, now: now) {
            sleep = .asleep(for: current.duration(at: now))
        } else if let awake = SleepHistory.awakeFor(sleeps, now: now) {
            sleep = .awake(for: awake)
        } else {
            sleep = .unknown
        }
    }

    /// True when none of the three has anything logged.
    public var isEmpty: Bool {
        sinceLastFeed == nil && sinceLastDiaper == nil && sleep == .unknown
    }
}

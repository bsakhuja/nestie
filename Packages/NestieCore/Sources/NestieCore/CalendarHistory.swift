import Foundation

// Logic behind the calendar History tab: month grid generation, per-day
// aggregation of every tracker, and marker levels. Pure Foundation, so it is
// testable with `swift test`. Per-day totals reuse `DailyTotals` (feeds and
// diapers), `SleepDayTotals` (overnight sleep clipped by day) and
// `BPRecord.category`; nothing is recomputed here.

// MARK: - Month grid

/// One month laid out as week rows for a calendar grid.
///
/// The first column follows `calendar.firstWeekday` (the locale's choice for
/// `Calendar.current`). Cells outside the month are `nil`, so the grid only
/// ever needs a month's worth of data.
public struct MonthGrid: Hashable, Sendable {
    /// Start of the first day of the month.
    public let month: Date
    /// The whole month: `start` is the first instant, `end` the first instant of the next month.
    public let interval: DateInterval
    /// Rows of seven cells, `nil` for padding before the 1st and after the last day.
    public let weeks: [[Date?]]
    /// Very short weekday symbols in column order ("S", "M", ...). Not unique, so index them.
    public let weekdayHeaders: [String]

    public init(containing date: Date, calendar: Calendar = .current) {
        let interval = calendar.dateInterval(of: .month, for: date)
            ?? DateInterval(start: calendar.startOfDay(for: date), duration: 24 * 3600)
        self.interval = interval
        self.month = interval.start

        let dayCount = calendar.range(of: .day, in: .month, for: interval.start)?.count ?? 30
        let firstWeekday = calendar.component(.weekday, from: interval.start)
        let leading = (firstWeekday - calendar.firstWeekday + 7) % 7

        var cells: [Date?] = Array(repeating: nil, count: leading)
        for offset in 0..<dayCount {
            cells.append(calendar.date(byAdding: .day, value: offset, to: interval.start))
        }
        while cells.count % 7 != 0 { cells.append(nil) }
        self.weeks = stride(from: 0, to: cells.count, by: 7).map { Array(cells[$0..<($0 + 7)]) }

        let symbols = calendar.veryShortStandaloneWeekdaySymbols
        self.weekdayHeaders = symbols.count == 7
            ? (0..<7).map { symbols[(calendar.firstWeekday - 1 + $0) % 7] }
            : ["S", "M", "T", "W", "T", "F", "S"]
    }

    /// The days of the month, in order.
    public var days: [Date] { weeks.flatMap { $0 }.compactMap { $0 } }

    /// The grid `months` away (negative for earlier).
    public func shifted(byMonths months: Int, calendar: Calendar = .current) -> MonthGrid {
        let target = calendar.date(byAdding: .month, value: months, to: month) ?? month
        return MonthGrid(containing: target, calendar: calendar)
    }

    public func contains(_ date: Date) -> Bool { interval.contains(date) }
}

// MARK: - What is tracked

/// A tracker that can put a marker on a calendar day. Raw values are stable.
public enum HistoryKind: String, CaseIterable, Sendable, Hashable, Identifiable {
    case feed, diaper, sleep, contraction, bloodPressure

    public var id: Self { self }

    public var title: String {
        switch self {
        case .feed: "Feeds"
        case .diaper: "Diapers"
        case .sleep: "Sleep"
        case .contraction: "Contractions"
        case .bloodPressure: "Blood pressure"
        }
    }

    /// The `AppMode` feature that owns this tracker.
    public var feature: Feature {
        switch self {
        case .feed: .feed
        case .diaper: .diapers
        case .sleep: .sleep
        case .contraction: .contractions
        case .bloodPressure: .bloodPressure
        }
    }

    /// Trackers the mode shows: pregnancy gets contractions and blood
    /// pressure, after birth gets feeds, diapers and sleep, both gets all.
    public static func kinds(for mode: AppMode) -> Set<HistoryKind> {
        Set(allCases.filter { mode.includes($0.feature) })
    }
}

/// How much of the data a month fetch has to cover. Sleeps are fetched by
/// start time, so a sleep that began before the window but runs into it needs
/// this much lookback. Nobody sleeps two days straight; a running sleep older
/// than this only shows from its start month on.
public enum HistoryWindow {
    public static let sleepLookback: TimeInterval = TimeInterval(2 * 24 * 3600)
    /// Earlier readings fetched alongside a day, for the "second high reading" context.
    public static let bloodPressureLookback: TimeInterval = BPThreshold.confirmationWindow
}

extension SleepRecord {
    /// Whether any part of this sleep falls inside `interval`. A running
    /// sleep counts up to `now`; one that hasn't started yet doesn't.
    public func overlaps(_ interval: DateInterval, now: Date) -> Bool {
        let end = endedAt ?? now
        return startedAt <= now && end > startedAt && startedAt < interval.end && end > interval.start
    }
}

// MARK: - Per-day aggregation

/// Value snapshots of everything logged in a window.
public struct HistoryInput: Sendable {
    public var feeds: [FeedRecord]
    public var diapers: [DiaperRecord]
    public var sleeps: [SleepRecord]
    public var contractions: [ContractionSample]
    public var bloodPressure: [BPRecord]

    public init(
        feeds: [FeedRecord] = [],
        diapers: [DiaperRecord] = [],
        sleeps: [SleepRecord] = [],
        contractions: [ContractionSample] = [],
        bloodPressure: [BPRecord] = []
    ) {
        self.feeds = feeds
        self.diapers = diapers
        self.sleeps = sleeps
        self.contractions = contractions
        self.bloodPressure = bloodPressure
    }
}

/// Everything about one calendar day.
public struct DaySummary: Hashable, Sendable {
    public let day: Date
    /// Feed and diaper counts (a feed counts on the day it started).
    public let totals: DailyTotals
    /// Sleep inside the day (overnight sleep clipped at midnight), naps that started on it.
    public let sleep: SleepDayTotals
    public let contractions: Int
    public let bloodPressureReadings: Int
    /// Worst category among the day's readings.
    public let highestBloodPressure: BPCategory?

    public init(day: Date, input: HistoryInput, now: Date, calendar: Calendar = .current) {
        self.day = calendar.startOfDay(for: day)
        totals = DailyTotals(feeds: input.feeds, diapers: input.diapers, on: day, calendar: calendar)
        sleep = SleepDayTotals(sleeps: input.sleeps, on: day, now: now, calendar: calendar)
        contractions = input.contractions.filter { calendar.isDate($0.startedAt, inSameDayAs: day) }.count
        let readings = input.bloodPressure.filter { calendar.isDate($0.measuredAt, inSameDayAs: day) }
        bloodPressureReadings = readings.count
        highestBloodPressure = readings.map(\.category).max()
    }

    /// The amount a marker of `kind` is scaled by: counts, or seconds for sleep.
    public func value(for kind: HistoryKind) -> Double {
        switch kind {
        case .feed: Double(totals.feeds)
        case .diaper: Double(totals.diapers)
        case .sleep: sleep.total
        case .contraction: Double(contractions)
        case .bloodPressure: Double(bloodPressureReadings)
        }
    }

    public var isEmpty: Bool { HistoryKind.allCases.allSatisfy { value(for: $0) == 0 } }
}

/// Marker intensity, spread across the month's range for that tracker
/// (quietest busy day to busiest), so small differences stay visible. If
/// every day with entries is the same, they all read as medium.
public enum MarkerLevel: Int, Comparable, Sendable, Hashable {
    case low = 1, medium, high

    public static func < (lhs: Self, rhs: Self) -> Bool { lhs.rawValue < rhs.rawValue }

    /// `nil` when there is nothing to mark. Thirds of `minimum...maximum`,
    /// where `minimum` is the smallest positive value in the month.
    public static func level(value: Double, minimum: Double, maximum: Double) -> MarkerLevel? {
        guard value > 0, maximum > 0 else { return nil }
        guard maximum > minimum else { return .medium }
        let ratio = min(1, max(0, (value - minimum) / (maximum - minimum)))
        if ratio <= 1.0 / 3.0 { return .low }
        if ratio <= 2.0 / 3.0 { return .medium }
        return .high
    }
}

public struct DayMarker: Hashable, Sendable, Identifiable {
    public let kind: HistoryKind
    public let level: MarkerLevel
    /// A blood pressure reading in the high range or worse that day.
    public let isAlert: Bool

    public var id: HistoryKind { kind }
}

/// A month's summaries, plus the scale markers are drawn on.
public struct MonthHistory: Sendable {
    public let grid: MonthGrid
    public let summaries: [Date: DaySummary]
    public let maxima: [HistoryKind: Double]
    /// Smallest positive daily value per tracker.
    public let minima: [HistoryKind: Double]
    private let calendar: Calendar

    /// `input` should cover at least the grid's interval (plus
    /// `HistoryWindow.sleepLookback` for sleeps); anything outside is ignored.
    public init(grid: MonthGrid, input: HistoryInput, now: Date, calendar: Calendar = .current) {
        self.grid = grid
        self.calendar = calendar
        var summaries: [Date: DaySummary] = [:]
        for day in grid.days {
            let summary = DaySummary(day: day, input: input, now: now, calendar: calendar)
            summaries[summary.day] = summary
        }
        self.summaries = summaries
        var maxima: [HistoryKind: Double] = [:]
        var minima: [HistoryKind: Double] = [:]
        for kind in HistoryKind.allCases {
            let values = summaries.values.map { $0.value(for: kind) }.filter { $0 > 0 }
            maxima[kind] = values.max() ?? 0
            minima[kind] = values.min() ?? 0
        }
        self.maxima = maxima
        self.minima = minima
    }

    public func summary(for day: Date) -> DaySummary? {
        summaries[calendar.startOfDay(for: day)]
    }

    /// Markers for the day in `HistoryKind` order, only for `kinds` that have something.
    public func markers(for day: Date, kinds: Set<HistoryKind>) -> [DayMarker] {
        guard let summary = summary(for: day) else { return [] }
        return HistoryKind.allCases.compactMap { kind in
            guard kinds.contains(kind),
                  let level = MarkerLevel.level(value: summary.value(for: kind), minimum: minima[kind] ?? 0, maximum: maxima[kind] ?? 0)
            else { return nil }
            let alert = kind == .bloodPressure && (summary.highestBloodPressure ?? .normal) >= .high
            return DayMarker(kind: kind, level: level, isAlert: alert)
        }
    }
}

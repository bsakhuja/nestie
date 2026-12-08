import Foundation

/// One row of the contraction history, with the start-to-start interval
/// from the previous contraction (`nil` for the first one).
public struct ContractionTimelineEntry<Element> {
    public let contraction: Element
    public let intervalSincePrevious: TimeInterval?
}

/// Summary statistics over a trailing window, plus 5-1-1 progress.
///
/// All inputs are explicit (`now`, `window`, `rule`) so results are
/// deterministic and testable. Input order doesn't matter; contractions are
/// sorted by start time internally. Contractions that start after `now`
/// (a bad manual edit) are ignored.
public struct ContractionStats: Hashable, Sendable {
    public static let defaultWindow: TimeInterval = 60 * 60

    public let now: Date
    public let window: TimeInterval
    /// Contractions that started inside the window, including an active one.
    public let count: Int
    /// Mean duration of finished contractions that started inside the window.
    public let averageDuration: TimeInterval?
    /// Mean start-to-start interval, using pairs where both starts are
    /// inside the window.
    public let averageInterval: TimeInterval?
    /// Start-to-start interval between the two most recent contractions.
    public let lastInterval: TimeInterval?
    public let fiveOneOne: FiveOneOneStatus

    public init<C: ContractionTiming>(
        contractions: [C],
        now: Date,
        window: TimeInterval = ContractionStats.defaultWindow,
        rule: FiveOneOneRule = .standard
    ) {
        self.now = now
        self.window = window

        let sorted = Self.sortedPast(contractions, now: now)
        let windowStart = now.addingTimeInterval(-window)
        let inWindow = sorted.filter { $0.startedAt > windowStart }

        count = inWindow.count

        let durations = inWindow.compactMap(\.duration)
        averageDuration = durations.isEmpty ? nil : durations.reduce(0, +) / Double(durations.count)

        let intervals = Self.startIntervals(inWindow)
        averageInterval = intervals.isEmpty ? nil : intervals.reduce(0, +) / Double(intervals.count)

        lastInterval = Self.startIntervals(sorted).last

        fiveOneOne = Self.evaluate(sorted, now: now, rule: rule)
    }

    // MARK: - Timeline

    /// History rows sorted newest first, each with its interval since the
    /// previous start. Future-dated contractions are kept (so they stay
    /// visible and editable) but sorted like any other.
    public static func timeline<C: ContractionTiming>(_ contractions: [C]) -> [ContractionTimelineEntry<C>] {
        let ascending = contractions.sorted { $0.startedAt < $1.startedAt }
        var rows: [ContractionTimelineEntry<C>] = []
        rows.reserveCapacity(ascending.count)
        for (index, contraction) in ascending.enumerated() {
            let interval = index == 0
                ? nil
                : contraction.startedAt.timeIntervalSince(ascending[index - 1].startedAt)
            rows.append(ContractionTimelineEntry(contraction: contraction, intervalSincePrevious: interval))
        }
        return Array(rows.reversed())
    }

    // MARK: - 5-1-1

    /// Walks backward from the most recent finished contraction while each
    /// one qualifies on duration and on its interval from the previous start.
    ///
    /// The streak is considered broken (status `.none`) if the most recent
    /// start, active or not, is already longer ago than the interval limit,
    /// or an active contraction started too long after the previous one:
    /// the pattern isn't continuing.
    static func evaluate(_ sorted: [ContractionSample], now: Date, rule: FiveOneOneRule) -> FiveOneOneStatus {
        guard let lastStart = sorted.last?.startedAt,
              now.timeIntervalSince(lastStart) <= rule.intervalLimit
        else { return .none }

        let finished = sorted.filter { !$0.isActive }
        guard let newest = finished.last, qualifiesOnDuration(newest, rule) else { return .none }

        // Any starts after the newest finished one (i.e. an active
        // contraction) must also keep the pace, or the pattern is broken.
        if let newestIndex = sorted.lastIndex(of: newest) {
            let trailing = sorted[newestIndex...]
            for (a, b) in zip(trailing, trailing.dropFirst())
            where b.startedAt.timeIntervalSince(a.startedAt) > rule.intervalLimit {
                return .none
            }
        }

        var first = finished.count - 1
        while first > 0 {
            let previous = finished[first - 1]
            let current = finished[first]
            let interval = current.startedAt.timeIntervalSince(previous.startedAt)
            guard interval <= rule.intervalLimit, qualifiesOnDuration(previous, rule) else { break }
            first -= 1
        }

        let streakCount = finished.count - first
        let sustained = newest.startedAt.timeIntervalSince(finished[first].startedAt)
        let progress = rule.sustainedFor > 0 ? min(1, max(0, sustained / rule.sustainedFor)) : 1
        return FiveOneOneStatus(
            streakCount: streakCount,
            sustained: sustained,
            progress: progress,
            isMet: sustained >= rule.sustainedFor
        )
    }

    private static func qualifiesOnDuration(_ c: ContractionSample, _ rule: FiveOneOneRule) -> Bool {
        guard let duration = c.duration else { return false }
        return duration >= rule.durationFloor
    }

    // MARK: - Helpers

    private static func sortedPast<C: ContractionTiming>(_ contractions: [C], now: Date) -> [ContractionSample] {
        contractions
            .lazy
            .filter { $0.startedAt <= now }
            .map { ContractionSample($0) }
            .sorted { $0.startedAt < $1.startedAt }
    }

    private static func startIntervals(_ sorted: [ContractionSample]) -> [TimeInterval] {
        zip(sorted, sorted.dropFirst()).map { $1.startedAt.timeIntervalSince($0.startedAt) }
    }
}

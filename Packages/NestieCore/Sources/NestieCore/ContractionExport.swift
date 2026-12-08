import Foundation

/// Plain-text and CSV renderings of a contraction session, for sharing with
/// a provider. Time zone and locale are parameters so output is testable.
public enum ContractionExport {
    public static func csv<C: ContractionTiming>(
        _ contractions: [C],
        timeZone: TimeZone = .current
    ) -> String {
        let iso = ISO8601DateFormatter()
        iso.timeZone = timeZone
        iso.formatOptions = [.withInternetDateTime]

        var lines = ["start,end,duration_seconds,interval_seconds,duration,interval"]
        for row in ContractionStats.timeline(contractions).reversed() {
            let c = row.contraction
            let fields: [String] = [
                iso.string(from: c.startedAt),
                c.endedAt.map(iso.string(from:)) ?? "",
                c.duration.map { String(Int($0.rounded())) } ?? "",
                row.intervalSincePrevious.map { String(Int($0.rounded())) } ?? "",
                c.duration.map(DurationFormat.clock) ?? "",
                row.intervalSincePrevious.map(DurationFormat.clock) ?? "",
            ]
            lines.append(fields.joined(separator: ","))
        }
        return lines.joined(separator: "\n") + "\n"
    }

    public static func plainText<C: ContractionTiming>(
        _ contractions: [C],
        stats: ContractionStats,
        rule: FiveOneOneRule = .standard,
        timeZone: TimeZone = .current,
        locale: Locale = .current
    ) -> String {
        let time = DateFormatter()
        time.locale = locale
        time.timeZone = timeZone
        time.dateStyle = .none
        time.timeStyle = .medium

        let header = DateFormatter()
        header.locale = locale
        header.timeZone = timeZone
        header.dateStyle = .medium
        header.timeStyle = .short

        var out: [String] = []
        out.append("Contractions, exported \(header.string(from: stats.now))")
        out.append("")
        out.append("Last \(Int(stats.window / 60)) minutes:")
        out.append("  Count: \(stats.count)")
        out.append("  Average duration: \(stats.averageDuration.map(DurationFormat.clock) ?? "n/a")")
        out.append("  Average interval (start to start): \(stats.averageInterval.map(DurationFormat.clock) ?? "n/a")")
        out.append("  \(rule.label) pattern held for: \(DurationFormat.clock(stats.fiveOneOne.sustained))")
        out.append("")
        out.append("Start        Duration  Interval")

        let rows = ContractionStats.timeline(contractions).reversed()
        var currentDay: DateComponents?
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        let dayFormatter = DateFormatter()
        dayFormatter.locale = locale
        dayFormatter.timeZone = timeZone
        dayFormatter.dateStyle = .full
        dayFormatter.timeStyle = .none

        for row in rows {
            let c = row.contraction
            let day = calendar.dateComponents([.year, .month, .day], from: c.startedAt)
            if day != currentDay {
                out.append("-- \(dayFormatter.string(from: c.startedAt)) --")
                currentDay = day
            }
            let duration = c.duration.map(DurationFormat.clock) ?? (c.isActive ? "active" : "?")
            let interval = row.intervalSincePrevious.map(DurationFormat.clock) ?? "-"
            out.append("\(time.string(from: c.startedAt).padding(toLength: 13, withPad: " ", startingAt: 0))"
                + "\(duration.padding(toLength: 10, withPad: " ", startingAt: 0))\(interval)")
        }
        out.append("")
        out.append("Interval = time from the start of one contraction to the start of the next.")
        return out.joined(separator: "\n") + "\n"
    }
}

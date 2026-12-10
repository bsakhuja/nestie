import NestieCore
import SwiftUI

/// Today's totals plus time since the last feed.
struct TodayPanel: View {
    let totals: DailyTotals
    let sinceLastFeed: TimeInterval?
    let unit: VolumeUnit

    @ScaledMetric(relativeTo: .title2) private var tileWidth: CGFloat = 96

    var body: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: tileWidth), spacing: 12, alignment: .topLeading)], alignment: .leading, spacing: 12) {
            TotalTile(
                title: "Last feed",
                text: sinceLastFeed.map { "\(DurationFormat.short($0)) ago" } ?? "–",
                spoken: sinceLastFeed.map { "\(spokenDuration($0)) ago" } ?? "None logged"
            )
            TotalTile(title: "Feeds", text: "\(totals.feeds)", spoken: "\(totals.feeds)")
            TotalTile(
                title: "Nursing",
                text: totals.nursingSessions == 0 ? "–" : DurationFormat.short(totals.nursingTime),
                spoken: totals.nursingSessions == 0 ? "None" : spokenDuration(totals.nursingTime)
            )
            TotalTile(
                title: "Bottle",
                text: totals.bottles == 0 ? "–" : unit.format(ml: totals.bottleML),
                spoken: totals.bottles == 0 ? "None" : unit.format(ml: totals.bottleML)
            )
            TotalTile(title: "Wet", text: "\(totals.wet)", spoken: "\(totals.wet)")
            TotalTile(title: "Dirty", text: "\(totals.dirty)", spoken: "\(totals.dirty)")
        }
        .padding(.vertical, 4)
    }
}

private struct TotalTile: View {
    let title: String
    let text: String
    let spoken: String

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(.subheadline)
                .foregroundStyle(.secondary)
            Text(text)
                .font(.title2.weight(.semibold))
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.6)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(title)
        .accessibilityValue(spoken)
    }
}

/// Section header: the day, and that day's counts.
struct DayHeader: View {
    let day: Date
    let totals: DailyTotals

    private var title: String {
        let calendar = Calendar.current
        if calendar.isDateInToday(day) { return "Today" }
        if calendar.isDateInYesterday(day) { return "Yesterday" }
        return day.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day())
    }

    private var summary: String {
        let feeds = totals.feeds == 1 ? "1 feed" : "\(totals.feeds) feeds"
        return "\(feeds) · \(totals.wet) wet · \(totals.dirty) dirty"
    }

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(title)
            Spacer(minLength: 8)
            Text(summary)
                .monospacedDigit()
        }
        .textCase(nil)
        .accessibilityElement(children: .combine)
    }
}

func spokenDuration(_ interval: TimeInterval) -> String {
    Duration.seconds(max(0, interval).rounded())
        .formatted(.units(allowed: [.hours, .minutes], width: .wide))
}

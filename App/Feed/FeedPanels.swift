import NestieCore
import SwiftUI

/// Adaptive grid of stat tiles for the "Today" sections.
struct TileGrid: View {
    struct Tile {
        let title: String
        let text: String
        let spoken: String
    }

    let tiles: [Tile]

    @ScaledMetric(relativeTo: .title2) private var tileWidth: CGFloat = 96

    var body: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: tileWidth), spacing: 12, alignment: .topLeading)], alignment: .leading, spacing: 12) {
            ForEach(tiles, id: \.title) { tile in
                VStack(alignment: .leading, spacing: 2) {
                    Text(tile.title)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                    Text(tile.text)
                        .font(.title2.weight(.semibold))
                        .monospacedDigit()
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(tile.title)
                .accessibilityValue(tile.spoken)
            }
        }
        .padding(.vertical, 4)
    }
}

/// Section header: the day, and that day's counts.
struct DayHeader: View {
    let day: Date
    let summary: String

    private var title: String {
        let calendar = Calendar.current
        if calendar.isDateInToday(day) { return "Today" }
        if calendar.isDateInYesterday(day) { return "Yesterday" }
        return day.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day())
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

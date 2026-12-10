import NestieCore
import SwiftUI

/// Average length, average spacing and count over the stats window.
struct SummaryPanel: View {
    let stats: ContractionStats

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .top, spacing: 12) { tiles }
            VStack(alignment: .leading, spacing: 12) { tiles }
        }
    }

    @ViewBuilder private var tiles: some View {
        StatTile(title: "Avg length", value: stats.averageDuration)
        StatTile(title: "Avg apart", value: stats.averageInterval)
        StatTile(title: "Count", text: "\(stats.count)", spoken: "\(stats.count)")
    }
}

private struct StatTile: View {
    let title: String
    let text: String
    let spoken: String

    init(title: String, text: String, spoken: String) {
        self.title = title
        self.text = text
        self.spoken = spoken
    }

    init(title: String, value: TimeInterval?) {
        self.init(
            title: title,
            text: value.map(DurationFormat.clock) ?? "–",
            spoken: value.map { Duration.seconds($0.rounded()).formatted(.units(allowed: [.minutes, .seconds], width: .wide)) } ?? "Not enough data"
        )
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(.subheadline)
                .foregroundStyle(.secondary)
            Text(text)
                .font(.title.weight(.semibold))
                .monospacedDigit()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(title)
        .accessibilityValue(spoken)
    }
}

/// Informational progress toward the provider-style "5-1-1" pattern.
struct FiveOneOnePanel: View {
    static let disclaimer = "General guideline only. Follow your provider's instructions and call them with any concerns."

    let status: FiveOneOneStatus
    let rule: FiveOneOneRule

    private var sustainedMinutes: Int { Int(status.sustained / 60) }
    private var targetMinutes: Int { Int(rule.sustainedFor / 60) }

    private var summary: String {
        if status.isMet {
            return "Pattern has held for \(sustainedMinutes) min"
        }
        if status.streakCount == 0 {
            return "Pattern not currently seen"
        }
        return "Held \(sustainedMinutes) of \(targetMinutes) min · \(status.streakCount) in a row"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("\(rule.label) pattern")
                    .font(.headline)
                Spacer()
                if status.isMet {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundStyle(Color(.success))
                        .accessibilityHidden(true)
                }
            }
            ProgressView(value: status.progress)
                .tint(status.isMet ? Color(.success) : Color.accentColor)
                .accessibilityHidden(true)
            Text(summary)
                .font(.subheadline)
            Text(Self.disclaimer)
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(rule.label) pattern. \(summary). \(Self.disclaimer)")
    }
}

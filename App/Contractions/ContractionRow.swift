import NestieCore
import SwiftUI

struct ContractionRow: View {
    let entry: ContractionTimelineEntry<Contraction>

    private var contraction: Contraction { entry.contraction }

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(contraction.startedAt, format: .dateTime.hour().minute().second())
                .font(.body.weight(.medium))
            Spacer(minLength: 12)
            VStack(alignment: .trailing, spacing: 2) {
                Text(durationText)
                    .font(.body.weight(.semibold))
                    .foregroundStyle(contraction.isActive ? Color(.activeText) : Color.primary)
                Text(intervalText)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                if let by = AuthorName.otherParent(contraction.loggedBy) {
                    Text("Logged by \(by)")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            .monospacedDigit()
        }
        .padding(.vertical, 4)
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityText)
        .accessibilityHint("Double-tap to edit.")
    }

    private var durationText: String {
        if contraction.isActive { return "In progress" }
        return contraction.duration.map(DurationFormat.clock) ?? "Check times"
    }

    private var intervalText: String {
        entry.intervalSincePrevious.map { "\(DurationFormat.clock($0)) apart" } ?? "First"
    }

    private var accessibilityText: String {
        let start = contraction.startedAt.formatted(date: .omitted, time: .shortened)
        let length: String = if contraction.isActive {
            "in progress"
        } else if let duration = contraction.duration {
            "lasted \(spoken(duration))"
        } else {
            "end time is before start time"
        }
        let apart = entry.intervalSincePrevious.map { ", \(spoken($0)) after the previous start" } ?? ", first contraction"
        let by = AuthorName.otherParent(contraction.loggedBy).map { ", logged by \($0)" } ?? ""
        return "Started \(start), \(length)\(apart)\(by)"
    }

    private func spoken(_ interval: TimeInterval) -> String {
        Duration.seconds(interval.rounded())
            .formatted(.units(allowed: [.hours, .minutes, .seconds], width: .wide))
    }
}

import NestieCore
import SwiftUI

struct FeedRow: View {
    let feed: Feed
    let unit: VolumeUnit

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Image(systemName: feed.kind == .breast ? "heart.fill" : "waterbottle.fill")
                .foregroundStyle(Color.accentColor)
                .frame(width: 24)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.body.weight(.medium))
                if let detail {
                    Text(detail)
                        .font(.subheadline)
                        .foregroundStyle(feed.isActive ? Color(.activeText) : .secondary)
                }
            }
            Spacer(minLength: 12)
            Text(feed.startedAt, format: .dateTime.hour().minute())
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .monospacedDigit()
        }
        .padding(.vertical, 2)
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityText)
        .accessibilityHint(feed.isActive ? "" : "Double-tap to edit.")
    }

    private var title: String {
        switch feed.kind {
        case .breast: "Nursed"
        case .bottle: "Bottle"
        }
    }

    private var detail: String? {
        switch feed.kind {
        case .breast:
            if feed.isActive { return "In progress" }
            let timer = feed.nursing
            let sides = BreastSide.allCases
                .compactMap { side -> String? in
                    let seconds = side == .left ? timer.left : timer.right
                    return seconds > 0 ? "\(side.initial) \(DurationFormat.short(seconds))" : nil
                }
            return sides.isEmpty ? nil : sides.joined(separator: " · ")
        case .bottle:
            let amount = feed.amountML.map(unit.format(ml:))
            let content = feed.bottleContent?.title.lowercased()
            let parts = [amount, content].compactMap { $0 }
            return parts.isEmpty ? nil : parts.joined(separator: " ")
        }
    }

    private var accessibilityText: String {
        let time = feed.startedAt.formatted(date: .omitted, time: .shortened)
        switch feed.kind {
        case .breast:
            if feed.isActive { return "Nursing in progress, started \(time)" }
            let timer = feed.nursing
            return "Nursed at \(time). Left \(spokenDuration(timer.left)), right \(spokenDuration(timer.right))."
        case .bottle:
            return "Bottle at \(time). \(detail ?? "")"
        }
    }
}

struct DiaperRow: View {
    let diaper: Diaper

    private var systemImage: String {
        switch diaper.kind {
        case .wet: "drop.fill"
        case .dirty: "smallcircle.filled.circle"
        case .both: "drop.circle.fill"
        }
    }

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Image(systemName: systemImage)
                .foregroundStyle(.secondary)
                .frame(width: 24)
                .accessibilityHidden(true)
            Text("Diaper · \(diaper.kind.title)")
                .font(.body.weight(.medium))
            Spacer(minLength: 12)
            Text(diaper.changedAt, format: .dateTime.hour().minute())
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .monospacedDigit()
        }
        .padding(.vertical, 2)
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(diaper.kind.title) diaper at \(diaper.changedAt.formatted(date: .omitted, time: .shortened))")
        .accessibilityHint("Double-tap to edit.")
    }
}

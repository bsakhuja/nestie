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
                if let by = AuthorName.otherParent(feed.loggedBy) {
                    Text("Logged by \(by)")
                        .font(.caption)
                        .foregroundStyle(.secondary)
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
        case .breast: "Breastfed"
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
                    return seconds > 0 ? "\(side.title) \(DurationFormat.short(seconds))" : nil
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
        let by = AuthorName.otherParent(feed.loggedBy).map { " Logged by \($0)." } ?? ""
        return baseAccessibilityText + by
    }

    private var baseAccessibilityText: String {
        let time = feed.startedAt.formatted(date: .omitted, time: .shortened)
        switch feed.kind {
        case .breast:
            if feed.isActive { return "Breastfeeding in progress, started \(time)" }
            let timer = feed.nursing
            return "Breastfed at \(time). Left breast \(spokenDuration(timer.left)), right breast \(spokenDuration(timer.right))."
        case .bottle:
            return "Bottle at \(time). \(detail ?? "")"
        }
    }
}

struct DiaperRow: View {
    let diaper: Diaper

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Image(systemName: diaper.kind.systemImage)
                .foregroundStyle(.secondary)
                .frame(width: 24)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text("Diaper · \(diaper.kind.title)")
                    .font(.body.weight(.medium))
                if let by = AuthorName.otherParent(diaper.loggedBy) {
                    Text("Logged by \(by)")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            Spacer(minLength: 12)
            Text(diaper.changedAt, format: .dateTime.hour().minute())
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .monospacedDigit()
        }
        .padding(.vertical, 2)
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(diaper.kind.title) diaper at \(diaper.changedAt.formatted(date: .omitted, time: .shortened))\(AuthorName.otherParent(diaper.loggedBy).map { ", logged by \($0)" } ?? "")")
        .accessibilityHint("Double-tap to edit.")
    }
}

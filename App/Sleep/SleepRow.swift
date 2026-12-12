import NestieCore
import SwiftUI

struct SleepRow: View {
    let sleep: Sleep

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Image(systemName: sleep.kind == .night ? "moon.stars.fill" : "zzz")
                .foregroundStyle(Color.accentColor)
                .frame(width: 24)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(sleep.kind.rowTitle)
                    .font(.body.weight(.medium))
                Text(detail)
                    .font(.subheadline)
                    .foregroundStyle(sleep.isActive ? Color(.activeText) : .secondary)
                if let by = AuthorName.otherParent(sleep.loggedBy) {
                    Text("Logged by \(by)")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(.vertical, 2)
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityText)
        .accessibilityHint("Double-tap to edit.")
    }

    private var startText: String { sleep.startedAt.formatted(date: .omitted, time: .shortened) }

    private var detail: String {
        guard let end = sleep.endedAt else { return "Asleep since \(startText)" }
        let length = DurationFormat.short(max(0, end.timeIntervalSince(sleep.startedAt)))
        return "\(startText) – \(end.formatted(date: .omitted, time: .shortened)) · \(length)"
    }

    private var accessibilityText: String {
        let by = AuthorName.otherParent(sleep.loggedBy).map { ", logged by \($0)" } ?? ""
        guard let end = sleep.endedAt else {
            return "\(sleep.kind.rowTitle), asleep since \(startText)\(by)"
        }
        let length = spokenDuration(max(0, end.timeIntervalSince(sleep.startedAt)))
        return "\(sleep.kind.rowTitle), \(startText) to \(end.formatted(date: .omitted, time: .shortened)), \(length)\(by)"
    }
}

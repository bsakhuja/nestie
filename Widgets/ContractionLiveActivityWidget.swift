import ActivityKit
import NestieCore
import SwiftUI
import WidgetKit

/// Lock Screen / Dynamic Island view of the contraction timer.
///
/// Timers use `Text(_:style: .timer)`, which the system animates without the
/// app sending updates every second. Note that a `.timer` Text claims all the
/// width it's offered, so every one here gets an explicit frame/alignment.
struct ContractionLiveActivityWidget: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: ContractionActivityAttributes.self) { context in
            LockScreenView(state: context.state, isStale: context.isStale)
                .activityBackgroundTint(Color.black.opacity(0.85))
                .activitySystemActionForegroundColor(.white)
        } dynamicIsland: { context in
            let state = context.state
            return DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    StatusLabel(state: state)
                        .font(.subheadline.weight(.semibold))
                        .padding(.leading, 6)
                        .padding(.top, 4)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    TimerText(state: state, alignment: .trailing)
                        .font(.system(.title, design: .rounded).weight(.bold))
                        .frame(maxWidth: 110, alignment: .trailing)
                        .padding(.trailing, 6)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    HStack(spacing: 12) {
                        SummaryText(state: state)
                            .font(.footnote)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        ToggleButton(isActive: state.isActive, style: .capsule)
                            .frame(width: 96, height: 40)
                    }
                    .padding(.horizontal, 6)
                    .padding(.top, 4)
                }
            } compactLeading: {
                Image(systemName: state.isActive ? "record.circle" : "timer")
                    .foregroundStyle(state.isActive ? Color.liveActivityActive : Color.secondary)
            } compactTrailing: {
                TimerText(state: state, alignment: .trailing)
                    .frame(maxWidth: 48)
            } minimal: {
                Image(systemName: "timer")
                    .foregroundStyle(state.isActive ? Color.liveActivityActive : Color.secondary)
            }
        }
    }
}

private extension ContractionActivityAttributes.ContentState {
    var isActive: Bool { activeStartedAt != nil }
}

/// "Contraction" (coral) while one is running, "Since last start" otherwise.
private struct StatusLabel: View {
    let state: ContractionActivityAttributes.ContentState

    var body: some View {
        Text(state.isActive ? "Contraction" : "Since last start")
            .foregroundStyle(state.isActive ? Color.liveActivityActive : Color.secondary)
            .lineLimit(1)
    }
}

/// Active: time since this contraction started. Resting: time since the last
/// one started (the interval building toward the next).
private struct TimerText: View {
    let state: ContractionActivityAttributes.ContentState
    var alignment: TextAlignment

    var body: some View {
        if let start = state.activeStartedAt ?? state.lastStartedAt {
            Text(start, style: .timer)
                .monospacedDigit()
                .multilineTextAlignment(alignment)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .foregroundStyle(state.isActive ? Color.liveActivityActive : Color.white)
        } else {
            Text("–")
        }
    }
}

/// One line: "Last 1:03 · 5:01 apart · 11 in last hour".
private struct SummaryText: View {
    let state: ContractionActivityAttributes.ContentState

    private var text: String {
        var parts: [String] = []
        if let duration = state.lastDuration { parts.append("Last \(DurationFormat.clock(duration))") }
        if let interval = state.lastInterval { parts.append("\(DurationFormat.clock(interval)) apart") }
        parts.append("\(state.countLastHour) in last hour")
        return parts.joined(separator: " · ")
    }

    var body: some View {
        Text(text)
            .monospacedDigit()
            .foregroundStyle(.secondary)
            .lineLimit(1)
            .minimumScaleFactor(0.8)
    }
}

private struct LockScreenView: View {
    let state: ContractionActivityAttributes.ContentState
    let isStale: Bool

    var body: some View {
        HStack(alignment: .center, spacing: 16) {
            VStack(alignment: .leading, spacing: 2) {
                StatusLabel(state: state)
                    .font(.subheadline.weight(.semibold))
                TimerText(state: state, alignment: .leading)
                    .font(.system(size: 40, weight: .bold, design: .rounded))
                    .frame(maxWidth: .infinity, alignment: .leading)
                if isStale {
                    Text("No recent contractions")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                } else {
                    SummaryText(state: state)
                        .font(.footnote)
                }
            }
            ToggleButton(isActive: state.isActive, style: .square)
                .frame(width: 76, height: 76)
        }
        .padding(16)
        .foregroundStyle(.white)
    }
}

/// Start/Stop. Runs `ToggleContractionIntent` in the app process without
/// opening the app.
private struct ToggleButton: View {
    enum Style { case square, capsule }

    let isActive: Bool
    let style: Style

    var body: some View {
        Button(intent: ToggleContractionIntent()) {
            Group {
                switch style {
                case .square:
                    VStack(spacing: 2) {
                        Image(systemName: isActive ? "stop.fill" : "play.fill")
                            .font(.title3)
                        Text(isActive ? "Stop" : "Start")
                            .font(.subheadline.weight(.semibold))
                    }
                case .capsule:
                    Label(isActive ? "Stop" : "Start", systemImage: isActive ? "stop.fill" : "play.fill")
                        .font(.subheadline.weight(.semibold))
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .foregroundStyle(isActive ? Color(.onActive) : Color(.onAccent))
            .background(isActive ? Color(.activeFill) : Color.liveActivityStart, in: shape)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(isActive ? "Stop contraction" : "Start contraction")
    }

    private var shape: AnyShape {
        switch style {
        case .square: AnyShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        case .capsule: AnyShape(Capsule())
        }
    }
}

#Preview("Lock Screen", as: .content, using: ContractionActivityAttributes()) {
    ContractionLiveActivityWidget()
} contentStates: {
    ContractionActivityAttributes.ContentState(
        activeStartedAt: .now.addingTimeInterval(-42),
        lastStartedAt: .now.addingTimeInterval(-42),
        lastDuration: 63,
        lastInterval: 301,
        countLastHour: 11
    )
    ContractionActivityAttributes.ContentState(
        activeStartedAt: nil,
        lastStartedAt: .now.addingTimeInterval(-130),
        lastDuration: 58,
        lastInterval: 295,
        countLastHour: 12
    )
}

#Preview("Island expanded", as: .dynamicIsland(.expanded), using: ContractionActivityAttributes()) {
    ContractionLiveActivityWidget()
} contentStates: {
    ContractionActivityAttributes.ContentState(
        activeStartedAt: .now.addingTimeInterval(-42),
        lastStartedAt: .now.addingTimeInterval(-42),
        lastDuration: 63,
        lastInterval: 301,
        countLastHour: 11
    )
}

#Preview("Island compact", as: .dynamicIsland(.compact), using: ContractionActivityAttributes()) {
    ContractionLiveActivityWidget()
} contentStates: {
    ContractionActivityAttributes.ContentState(
        activeStartedAt: nil,
        lastStartedAt: .now.addingTimeInterval(-130),
        lastDuration: 58,
        lastInterval: 295,
        countLastHour: 12
    )
}

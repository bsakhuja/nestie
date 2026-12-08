import ActivityKit
import NestieCore
import SwiftUI
import WidgetKit

/// Lock Screen / Dynamic Island view of the contraction timer.
///
/// Timers use `Text(_:style: .timer)`, which the system animates without
/// the app sending updates every second (Live Activities can't tick
/// themselves otherwise, and frequent updates are budgeted).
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
                    Label(state.activeStartedAt == nil ? "Resting" : "Contraction", systemImage: "timer")
                        .font(.headline)
                        .foregroundStyle(state.activeStartedAt == nil ? Color.secondary : Color.red)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    PrimaryTimer(state: state)
                        .font(.title2.weight(.bold))
                }
                DynamicIslandExpandedRegion(.bottom) {
                    DetailLine(state: state)
                        .font(.subheadline)
                }
            } compactLeading: {
                Image(systemName: state.activeStartedAt == nil ? "pause.circle" : "record.circle")
                    .foregroundStyle(state.activeStartedAt == nil ? Color.secondary : Color.red)
            } compactTrailing: {
                PrimaryTimer(state: state)
                    .frame(maxWidth: 56)
            } minimal: {
                Image(systemName: "timer")
                    .foregroundStyle(state.activeStartedAt == nil ? Color.secondary : Color.red)
            }
        }
    }
}

/// Active: time since this contraction started. Resting: time since the
/// last one started (i.e. the interval building up to the next).
private struct PrimaryTimer: View {
    let state: ContractionActivityAttributes.ContentState

    var body: some View {
        if let start = state.activeStartedAt ?? state.lastStartedAt {
            Text(start, style: .timer)
                .monospacedDigit()
                .multilineTextAlignment(.trailing)
                .foregroundStyle(state.activeStartedAt == nil ? Color.primary : Color.red)
        } else {
            Text("–")
        }
    }
}

private struct DetailLine: View {
    let state: ContractionActivityAttributes.ContentState

    var body: some View {
        HStack {
            if let duration = state.lastDuration {
                Text("Last \(DurationFormat.clock(duration))")
            }
            if let interval = state.lastInterval {
                Text("· \(DurationFormat.clock(interval)) apart")
            }
            Spacer()
            Text("\(state.countLastHour) in last hour")
        }
        .monospacedDigit()
        .foregroundStyle(.secondary)
    }
}

private struct LockScreenView: View {
    let state: ContractionActivityAttributes.ContentState
    let isStale: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline) {
                Text(state.activeStartedAt == nil ? "Since last start" : "Contraction")
                    .font(.headline)
                    .foregroundStyle(state.activeStartedAt == nil ? Color.secondary : Color.red)
                Spacer()
                PrimaryTimer(state: state)
                    .font(.system(.largeTitle, design: .rounded).weight(.bold))
            }
            DetailLine(state: state)
                .font(.subheadline)
            if isStale {
                Text("No recent contractions. Open Nestie to update.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
        .padding()
        .foregroundStyle(.white)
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

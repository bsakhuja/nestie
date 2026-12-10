import NestieCore
import SwiftUI

/// Bottom bar: pick Night or Nap (pre-selected by time of day) and start,
/// or, while asleep, a live elapsed timer with a Wake button.
struct SleepQuickBar: View {
    let active: Sleep?
    let suggestedKind: SleepKind
    let onStart: (SleepKind) -> Void
    let onWake: () -> Void

    /// User's explicit pick; `nil` follows the time-of-day suggestion.
    @State private var picked: SleepKind?

    var body: some View {
        VStack(spacing: 10) {
            if let active {
                SleepRunningCard(sleep: active, onWake: onWake)
            } else {
                idleControls
            }
        }
        .quickBarChrome()
    }

    private var kind: SleepKind { picked ?? suggestedKind }

    private var idleControls: some View {
        VStack(spacing: 10) {
            Picker("Type", selection: Binding(get: { kind }, set: { picked = $0 })) {
                ForEach(SleepKind.allCases) { Text($0.title).tag($0) }
            }
            .pickerStyle(.segmented)

            Button {
                onStart(kind)
                picked = nil
            } label: {
                QuickButtonLabel(title: "Start \(kind.title.lowercased()) sleep", systemImage: kind == .night ? "moon.stars.fill" : "zzz")
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Start \(kind.title.lowercased()) sleep")
            .accessibilityHint("Baby has fallen asleep.")
        }
    }
}

/// The running-sleep card: type, live elapsed time and a Wake button. Used by
/// the Sleep tab's bottom bar and the Today screen.
struct SleepRunningCard: View {
    let sleep: Sleep
    let onWake: () -> Void

    @ScaledMetric(relativeTo: .headline) private var buttonHeight: CGFloat = 52

    var body: some View {
        VStack(spacing: 12) {
            VStack(spacing: 2) {
                Text(sleep.kind.rowTitle)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Color(.activeText))
                // System-rendered timer: no per-second view updates, and it
                // is derived from the stored start time.
                Text(timerInterval: sleep.startedAt...Date.distantFuture, countsDown: false)
                    .font(.system(.largeTitle, design: .rounded, weight: .bold))
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
                    .multilineTextAlignment(.center)
            }
            .frame(maxWidth: .infinity)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Asleep")
            .accessibilityValue("Since \(sleep.startedAt.formatted(date: .omitted, time: .shortened))")

            Button(action: onWake) {
                Label("Baby woke up", systemImage: "sun.max.fill")
                    .font(.headline)
                    .foregroundStyle(Color(.onActive))
                    .frame(maxWidth: .infinity, minHeight: buttonHeight)
            }
            .buttonStyle(.borderedProminent)
            .tint(Color(.activeFill))
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            .accessibilityLabel("Baby woke up")
            .accessibilityHint("Ends the sleep.")
        }
        .padding(14)
        .background(
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .fill(Color(.secondarySystemGroupedBackground))
                .shadow(color: .black.opacity(0.18), radius: 10, y: 4)
        )
    }
}

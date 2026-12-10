import NestieCore
import SwiftUI

/// Bottom quick-add bar. While nursing, the two side buttons become the
/// live timer with Switch and Done, so the controls stay under the thumb.
struct FeedQuickBar: View {
    let active: Feed?
    let suggestedSide: BreastSide
    let onNurse: (BreastSide) -> Void
    let onSwitch: () -> Void
    let onStop: () -> Void
    let onBottle: () -> Void
    let onDiaper: (DiaperKind) -> Void

    var body: some View {
        VStack(spacing: 10) {
            if let active {
                NursingControls(timer: active.nursing, onSwitch: onSwitch, onStop: onStop)
            } else {
                HStack(spacing: 10) {
                    ForEach(BreastSide.allCases) { side in
                        Button { onNurse(side) } label: {
                            QuickButtonLabel(
                                title: "Nurse \(side.initial)",
                                systemImage: "heart.fill",
                                badge: side == suggestedSide ? "Next" : nil
                            )
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Start nursing, \(side.title.lowercased()) side")
                        .accessibilityHint(side == suggestedSide ? "Suggested next side." : "")
                    }
                }
            }
            HStack(spacing: 10) {
                Button(action: onBottle) {
                    QuickButtonLabel(title: "Bottle", systemImage: "waterbottle.fill")
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Log bottle")

                Menu {
                    ForEach(DiaperKind.allCases) { kind in
                        Button(kind.title) { onDiaper(kind) }
                    }
                } label: {
                    QuickButtonLabel(title: "Diaper", systemImage: "plus.circle.fill")
                }
                .accessibilityLabel("Log diaper")
            }
        }
        .padding(.horizontal, 20)
        .padding(.top, 16)
        .padding(.bottom, 12)
        .background {
            LinearGradient(
                colors: [Color(.systemGroupedBackground).opacity(0), Color(.systemGroupedBackground).opacity(0.95)],
                startPoint: .top,
                endPoint: .bottom
            )
            .allowsHitTesting(false)
        }
    }
}

private struct QuickButtonLabel: View {
    let title: String
    let systemImage: String
    var badge: String?

    @ScaledMetric(relativeTo: .headline) private var height: CGFloat = 56

    var body: some View {
        VStack(spacing: 2) {
            Label(title, systemImage: systemImage)
                .font(.headline)
            if let badge {
                Text(badge)
                    .font(.caption2.weight(.semibold))
                    .textCase(.uppercase)
            }
        }
        .lineLimit(1)
        .minimumScaleFactor(0.7)
        .padding(.horizontal, 8)
        .frame(maxWidth: .infinity, minHeight: height)
        .foregroundStyle(Color.accentColor)
        .background(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .fill(Color.accentColor.opacity(0.15))
        )
        .contentShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
    }
}

/// Live per-side nursing timer. The running side uses a system-rendered
/// timer text (no view update per second), offset by its banked time so it
/// shows that side's total.
struct NursingControls: View {
    let timer: NursingTimer
    let onSwitch: () -> Void
    let onStop: () -> Void

    @ScaledMetric(relativeTo: .headline) private var buttonHeight: CGFloat = 52

    var body: some View {
        VStack(spacing: 12) {
            HStack(spacing: 12) {
                ForEach(BreastSide.allCases) { side in
                    sideCell(side)
                }
            }
            HStack(spacing: 10) {
                Button(action: onSwitch) {
                    Label("Switch to \(timer.activeSide?.other.initial ?? "")", systemImage: "arrow.left.arrow.right")
                        .font(.headline)
                        .frame(maxWidth: .infinity, minHeight: buttonHeight)
                }
                .buttonStyle(.bordered)
                .accessibilityLabel("Switch to \(timer.activeSide?.other.title.lowercased() ?? "other") side")

                Button(action: onStop) {
                    Label("Done", systemImage: "stop.fill")
                        .font(.headline)
                        .foregroundStyle(Color(.onActive))
                        .frame(maxWidth: .infinity, minHeight: buttonHeight)
                }
                .buttonStyle(.borderedProminent)
                .tint(Color(.activeFill))
                .accessibilityLabel("Finish nursing")
            }
            .lineLimit(1)
            .minimumScaleFactor(0.7)
        }
        .padding(14)
        .background(
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .fill(Color(.secondarySystemGroupedBackground))
                .shadow(color: .black.opacity(0.18), radius: 10, y: 4)
        )
    }

    private func banked(_ side: BreastSide) -> TimeInterval {
        side == .left ? timer.left : timer.right
    }

    @ViewBuilder
    private func sideCell(_ side: BreastSide) -> some View {
        let isRunning = side == timer.activeSide
        VStack(spacing: 2) {
            Text(side.title)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(isRunning ? Color(.activeText) : .secondary)
            Group {
                if isRunning, let since = timer.activeSince {
                    Text(timerInterval: since.addingTimeInterval(-banked(side))...Date.distantFuture, countsDown: false)
                } else {
                    Text(DurationFormat.clock(banked(side)))
                        .foregroundStyle(.secondary)
                }
            }
            .font(.system(.title, design: .rounded, weight: .bold))
            .monospacedDigit()
            .lineLimit(1)
            .minimumScaleFactor(0.5)
            .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(side.title) side")
        .accessibilityValue(isRunning ? "Running" : spokenDuration(banked(side)))
    }
}

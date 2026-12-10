import NestieCore
import SwiftUI

/// Bottom quick-add bar. While nursing, it becomes the live per-breast
/// timer with Switch and Done, so the controls stay under the thumb.
struct FeedQuickBar: View {
    let active: Feed?
    let suggestedSide: BreastSide
    let onNurse: (BreastSide) -> Void
    let onSwitch: () -> Void
    let onStop: () -> Void
    let onBottle: () -> Void

    @State private var showsSideInfo = false

    var body: some View {
        VStack(spacing: 8) {
            if let active {
                NursingControls(timer: active.nursing, onSwitch: onSwitch, onStop: onStop)
            } else {
                HStack(spacing: 6) {
                    Text("Breastfeeding? Tap the breast baby starts on.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 0)
                    sideInfoButton
                }
                HStack(spacing: 10) {
                    ForEach(BreastSide.allCases) { side in
                        Button { onNurse(side) } label: {
                            QuickButtonLabel(
                                title: side.breastTitle,
                                systemImage: nil,
                                badge: side == suggestedSide ? "Next" : nil
                            )
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Start breastfeeding on the \(side.title.lowercased()) breast")
                        .accessibilityHint(side == suggestedSide ? "Suggested, since the other side was used last." : "")
                    }
                    Button(action: onBottle) {
                        QuickButtonLabel(title: "Bottle", systemImage: "waterbottle.fill")
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Log bottle")
                }
            }
        }
        .quickBarChrome()
    }

    private var sideInfoButton: some View {
        Button { showsSideInfo = true } label: {
            Image(systemName: "info.circle")
                .font(.body)
                .frame(minWidth: 44, minHeight: 32)
        }
        .accessibilityLabel("About left and right")
        .popover(isPresented: $showsSideInfo) {
            SideInfo()
                .presentationCompactAdaptation(.popover)
        }
    }
}

/// What Left and Right mean, for whoever is holding the phone.
private struct SideInfo: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Left and right")
                .font(.headline)
            Text("The breast baby is feeding from, from the parent's point of view. Tap the side baby starts on, tap Switch when baby changes sides, and Done at the end. Each side is timed separately.")
            Text("\"Next\" marks the side that wasn't used last time, because many parents alternate which side they start on. Follow your provider's or lactation consultant's advice.")
                .foregroundStyle(.secondary)
        }
        .font(.subheadline)
        .padding()
        .frame(idealWidth: 320)
        .fixedSize(horizontal: false, vertical: true)
    }
}

struct QuickButtonLabel: View {
    let title: String
    let systemImage: String?
    var badge: String?

    @ScaledMetric(relativeTo: .headline) private var height: CGFloat = 56

    var body: some View {
        VStack(spacing: 2) {
            Group {
                if let systemImage {
                    Label(title, systemImage: systemImage)
                } else {
                    Text(title)
                }
            }
            .font(.headline)
            if let badge {
                Text(badge)
                    .font(.caption2.weight(.semibold))
                    .textCase(.uppercase)
            }
        }
        .lineLimit(1)
        .minimumScaleFactor(0.7)
        .padding(.horizontal, 6)
        .frame(maxWidth: .infinity, minHeight: height)
        .foregroundStyle(Color.accentColor)
        .background(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .fill(Color.accentColor.opacity(0.15))
        )
        .contentShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
    }
}

extension View {
    /// Padding and the fade behind a bottom quick-add bar, so rows that
    /// scroll underneath don't run into its edge.
    func quickBarChrome() -> some View {
        padding(.horizontal, 20)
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

/// Live per-breast nursing timer. The running side uses a system-rendered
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
                    Label("Switch to \(timer.activeSide?.other.title ?? "other")", systemImage: "arrow.left.arrow.right")
                        .font(.headline)
                        .frame(maxWidth: .infinity, minHeight: buttonHeight)
                }
                .buttonStyle(.bordered)
                .accessibilityLabel("Switch to the \(timer.activeSide?.other.title.lowercased() ?? "other") breast")

                Button(action: onStop) {
                    Label("Done", systemImage: "stop.fill")
                        .font(.headline)
                        .foregroundStyle(Color(.onActive))
                        .frame(maxWidth: .infinity, minHeight: buttonHeight)
                }
                .buttonStyle(.borderedProminent)
                .tint(Color(.activeFill))
                .accessibilityLabel("Finish breastfeeding")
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
            Text(side.breastTitle)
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
        .accessibilityLabel(side.breastTitle)
        .accessibilityValue(isRunning ? "Running" : spokenDuration(banked(side)))
    }
}

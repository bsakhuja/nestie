import NestieCore
import SwiftUI

/// The dominant Start/Stop control. Sits at the bottom of the screen, where
/// a thumb reaches it one-handed.
struct TimerButton: View {
    let activeStartedAt: Date?
    let now: Date
    let action: () -> Void

    @ScaledMetric(relativeTo: .largeTitle) private var timerSize: CGFloat = 72
    @ScaledMetric(relativeTo: .largeTitle) private var labelSize: CGFloat = 34

    private var isActive: Bool { activeStartedAt != nil }
    private var elapsed: TimeInterval {
        activeStartedAt.map { max(0, now.timeIntervalSince($0)) } ?? 0
    }

    var body: some View {
        Button(action: action) {
            VStack(spacing: 4) {
                Text(isActive ? "STOP" : "START")
                    .font(.system(size: labelSize, weight: .heavy, design: .rounded))
                    .tracking(2)
                if isActive {
                    Text(DurationFormat.clock(elapsed))
                        .font(.system(size: timerSize, weight: .bold, design: .rounded))
                        .monospacedDigit()
                        .contentTransition(.numericText())
                } else {
                    Text("Tap when a contraction begins")
                        .font(.headline)
                }
            }
            .lineLimit(1)
            .minimumScaleFactor(0.5)
            .padding()
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .foregroundStyle(isActive ? Color.white : Color.black)
            .background(
                RoundedRectangle(cornerRadius: 36, style: .continuous)
                    .fill(isActive ? Color.red : Color.accentColor)
            )
            .contentShape(RoundedRectangle(cornerRadius: 36, style: .continuous))
        }
        .buttonStyle(PressScaleButtonStyle())
        .accessibilityLabel(isActive ? "Stop contraction" : "Start contraction")
        .accessibilityValue(isActive ? Text("Elapsed \(Duration.seconds(elapsed.rounded()), format: .units(allowed: [.hours, .minutes, .seconds], width: .wide))") : Text("No contraction in progress"))
        .accessibilityHint("Tip: two-finger double-tap anywhere also starts or stops.")
    }
}

private struct PressScaleButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .animation(.easeOut(duration: 0.1), value: configuration.isPressed)
    }
}

#Preview("Idle") {
    TimerButton(activeStartedAt: nil, now: .now) {}
        .frame(height: 320)
        .padding()
}

#Preview("Running") {
    TimerButton(activeStartedAt: Date.now.addingTimeInterval(-47), now: .now) {}
        .frame(height: 320)
        .padding()
}

import NestieCore
import SwiftUI

/// The dominant Start/Stop control. Sits at the bottom of the screen, where
/// a thumb reaches it one-handed.
struct TimerButton: View {
    let activeStartedAt: Date?
    let action: () -> Void

    @ScaledMetric(relativeTo: .largeTitle) private var timerSize: CGFloat = 72
    @ScaledMetric(relativeTo: .largeTitle) private var labelSize: CGFloat = 34

    private var isActive: Bool { activeStartedAt != nil }

    var body: some View {
        Button(action: action) {
            VStack(spacing: 4) {
                Text(isActive ? "STOP" : "START")
                    .font(.system(size: labelSize, weight: .heavy, design: .rounded))
                    .tracking(2)
                if let activeStartedAt {
                    // Rendered and advanced by the system, like the Live
                    // Activity timer: no view update per second.
                    Text(timerInterval: activeStartedAt...Date.distantFuture, countsDown: false)
                        .font(.system(size: timerSize, weight: .bold, design: .rounded))
                        .monospacedDigit()
                        .multilineTextAlignment(.center)
                } else {
                    Text("Tap when a contraction begins")
                        .font(.headline)
                }
            }
            .lineLimit(1)
            .minimumScaleFactor(0.5)
            .padding()
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .foregroundStyle(isActive ? Color(.onActive) : Color(.onAccent))
            .background(
                RoundedRectangle(cornerRadius: 36, style: .continuous)
                    .fill(isActive ? Color(.activeFill) : Color.accentColor)
            )
            .contentShape(RoundedRectangle(cornerRadius: 36, style: .continuous))
        }
        .buttonStyle(PressScaleButtonStyle())
        .accessibilityLabel(isActive ? "Stop contraction" : "Start contraction")
        // The timer text updates itself, so give VoiceOver the start time
        // rather than an elapsed value that would be stale.
        .accessibilityValue(activeStartedAt.map { Text("Started at \($0, format: .dateTime.hour().minute().second())") } ?? Text("No contraction in progress"))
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
    TimerButton(activeStartedAt: nil) {}
        .frame(height: 320)
        .padding()
}

#Preview("Running") {
    TimerButton(activeStartedAt: Date.now.addingTimeInterval(-47)) {}
        .frame(height: 320)
        .padding()
}

import SwiftUI

/// Continues the static launch screen (LaunchBackground + LaunchWordmark, see
/// Info.plist) and then fades away. The launch mark is the "nestie" wordmark.
///
/// There's no artificial wait for data: the app is already built and
/// interactive underneath, and the overlay stops taking touches the moment it
/// starts fading. With Reduce Motion it's removed without animation.
struct SplashView: View {
    /// Called once the overlay is fully gone.
    var onFinished: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isFading = false

    var body: some View {
        ZStack {
            Color(.launchBackground)
            // Same asset and point size as the launch screen, centered the
            // same way, so the hand-off doesn't jump.
            Image(.launchWordmark)
                .accessibilityHidden(true)
        }
        // The launch screen centers in the full screen, not the safe area.
        .ignoresSafeArea()
        .opacity(isFading ? 0 : 1)
        .allowsHitTesting(!isFading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Nestie")
        .task {
            if reduceMotion {
                onFinished()
                return
            }
            try? await Task.sleep(for: .milliseconds(350))
            withAnimation(.easeInOut(duration: 0.3)) { isFading = true }
            try? await Task.sleep(for: .milliseconds(300))
            onFinished()
        }
    }
}

#Preview {
    SplashView {}
}

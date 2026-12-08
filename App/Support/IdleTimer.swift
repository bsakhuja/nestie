import SwiftUI
import UIKit

private struct KeepScreenAwake: ViewModifier {
    @Environment(\.scenePhase) private var scenePhase
    @State private var isVisible = false

    func body(content: Content) -> some View {
        content
            .onAppear { isVisible = true; apply() }
            .onDisappear { isVisible = false; apply() }
            .onChange(of: scenePhase) { apply() }
    }

    private func apply() {
        // Only while this view is on screen and the app is foreground.
        UIApplication.shared.isIdleTimerDisabled = isVisible && scenePhase == .active
    }
}

extension View {
    /// Keeps the display awake while this view is visible.
    func keepsScreenAwake() -> some View { modifier(KeepScreenAwake()) }
}

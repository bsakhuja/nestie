import Foundation
import SwiftData

/// App-side implementation of the Live Activity / Shortcuts intents.
@MainActor
enum ContractionIntentHandler {
    static func toggle() {
        let store = ContractionStore(context: AppModelContainer.shared.mainContext, clock: .system)
        store.toggle(active: store.activeContraction())
        // The view's onChange also syncs when the UI is alive; when the app
        // was launched in the background for this intent, nobody else will.
        ContractionLiveActivity.shared.sync(with: store.allSamples(), now: .now)
    }
}

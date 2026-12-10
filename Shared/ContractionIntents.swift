import AppIntents
import Foundation

// Compiled into both targets: the widget extension needs the types to build
// `Button(intent:)`, but LiveActivityIntent.perform() always runs in the app
// process (launching it in the background if needed), so the real work is
// behind NESTIE_APP, which only the app target defines.

/// Start a contraction, or stop the one in progress. Also shows up in
/// Shortcuts, so it can be put on the Action button.
struct ToggleContractionIntent: LiveActivityIntent {
    static var title: LocalizedStringResource { "Start or Stop Contraction" }
    static var description: IntentDescription {
        IntentDescription("Starts timing a contraction, or stops the one in progress.")
    }

    init() {}

    @MainActor
    func perform() async throws -> some IntentResult {
        #if NESTIE_APP
        ContractionIntentHandler.toggle()
        #endif
        return .result()
    }
}

import Foundation

/// Single source for user-facing safety and privacy copy, so the
/// contraction panel, Settings and future features (e.g. blood pressure
/// thresholds) say the same thing.
enum Disclaimers {
    /// One-liner shown under the 5-1-1 progress panel.
    static let fiveOneOne = "General guideline only. Follow your provider's instructions and call them with any concerns."

    /// Short note shown with every blood pressure reading and in the editor.
    static let bloodPressure = "General guidance only, not a diagnosis. Your provider may set different targets. Follow their instructions and contact them with any concerns."

    struct Item: Identifiable {
        let title: String
        let body: String
        var id: String { title }
    }

    /// Full text for the Settings › Disclaimers screen.
    static let items: [Item] = [
        Item(
            title: "Not medical advice",
            body: "Nestie helps you keep a personal record. It does not diagnose, treat or monitor any condition, and it is not a substitute for care from a doctor, midwife or other qualified provider."
        ),
        Item(
            title: "Guidance is general",
            body: "Patterns such as 5-1-1 for contractions, and any other thresholds shown in the app, are common general guidance. Your provider may give you different instructions for your pregnancy or your baby. Always follow their advice."
        ),
        Item(
            title: "When to get help",
            body: "Don't wait on the app. Call your provider or emergency services right away for urgent symptoms, such as heavy bleeding, your water breaking, your baby moving less than usual, severe or constant pain, or anything that worries you."
        ),
        Item(
            title: "Blood pressure",
            body: "Readings are compared with common pregnancy guidance (for example, 140/90 or higher on two readings at least 4 hours apart is treated as high, and 160/110 or higher as severe). A single reading can be affected by how and when you measure, so use a validated cuff, rest first, and follow your provider's plan. Severe-range readings, or high readings with a bad headache, vision changes, upper belly pain or sudden swelling, need urgent medical attention."
        ),
        Item(
            title: "Check your entries",
            body: "Times and totals are only as accurate as what is logged. Bring your own notes to appointments and confirm anything important with your provider."
        ),
    ]

    /// Privacy statement for the About section.
    static let privacy = "Your data is stored on this device. If you turn on iCloud sync, feeds, diapers, sleep and contractions are also stored in your own iCloud account through Apple's CloudKit, and, if you invite a partner, shared with the person you choose. If you turn on Apple Health sync for blood pressure, readings are shared with Apple Health under its own privacy controls. Nestie has no accounts of its own, no servers and no analytics or tracking."
}

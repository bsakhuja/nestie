import Foundation

/// Single source for user-facing safety and privacy copy, so the
/// contraction panel, Settings and future features (e.g. blood pressure
/// thresholds) say the same thing.
enum Disclaimers {
    /// One-liner shown under the 5-1-1 progress panel.
    static let fiveOneOne = "General guideline only. Follow your provider's instructions and call them with any concerns."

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
            title: "Check your entries",
            body: "Times and totals are only as accurate as what is logged. Bring your own notes to appointments and confirm anything important with your provider."
        ),
    ]

    /// Privacy statement for the About section. Update when CloudKit
    /// sharing ships, since data will then also live in the user's iCloud.
    static let privacy = "Your data is stored on this device only. Nestie has no accounts, no servers and no analytics or tracking."
}

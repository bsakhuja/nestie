import Foundation

/// This parent's display name, stamped on entries they log (`loggedBy`).
/// Asked for when sync is turned on or an invite is accepted; `nil` until
/// then, so nothing is labelled for a single-parent install.
enum AuthorName {
    static let defaultsKey = "authorName"

    static var current: String? {
        let trimmed = UserDefaults.standard.string(forKey: defaultsKey)?
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard let trimmed, !trimmed.isEmpty else { return nil }
        return trimmed
    }
}

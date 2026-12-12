import Foundation

/// This parent's display name, stamped on entries they log (`loggedBy`).
/// Asked for when sync is turned on or an invite is accepted; `nil` until
/// then, so nothing is labelled for a single-parent install.
enum AuthorName {
    static let defaultsKey = "authorName"

    /// The other parent's name, for row labels. `nil` (show nothing) when sync
    /// is off, the entry has no author, or you logged it yourself.
    static func otherParent(_ loggedBy: String?) -> String? {
        #if DEBUG
        // Lets the debug menu's mock entries show the label with sync off.
        if loggedBy == "Mock" { return loggedBy }
        #endif
        guard SyncSettings.isEnabled, let loggedBy, !loggedBy.isEmpty, loggedBy != current else { return nil }
        return loggedBy
    }

    static var current: String? {
        let trimmed = UserDefaults.standard.string(forKey: defaultsKey)?
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard let trimmed, !trimmed.isEmpty else { return nil }
        return trimmed
    }
}

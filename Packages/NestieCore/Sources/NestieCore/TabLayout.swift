import Foundation

/// Resolves which tabs the tab bar shows, and in what order, from the
/// user's customisation layered on top of the mode.
///
/// The mode decides which tabs are *available*; the user's hidden set and
/// order only act within that. Hidden and order are stored independently of
/// the mode, so switching modes never forgets a choice. Generic over the tab
/// identifier so the app can use its own enum and tests can use strings.
public enum TabLayout {
    /// - Parameters:
    ///   - available: tabs the mode allows (and that are built), in default order.
    ///   - pinnedFirst: tabs always shown, in this order, before everything else (Today).
    ///   - pinnedLast: tabs always shown, in this order, after everything else (Settings).
    ///   - hidden: tabs the user turned off. Ignored for pinned tabs.
    ///   - order: the user's preferred order. Unknown, hidden or pinned ids
    ///     are skipped; available tabs it doesn't mention keep their default
    ///     order after the mentioned ones.
    /// - Returns: never empty unless `available` and both pinned lists are.
    public static func resolve<ID: Hashable>(
        available: [ID],
        pinnedFirst: [ID] = [],
        pinnedLast: [ID] = [],
        hidden: Set<ID> = [],
        order: [ID] = []
    ) -> [ID] {
        let pinned = Set(pinnedFirst).union(pinnedLast)
        let candidates = available.filter { !pinned.contains($0) && !hidden.contains($0) }
        let candidateSet = Set(candidates)

        var seen = Set<ID>()
        var ordered: [ID] = []
        for id in order where candidateSet.contains(id) && seen.insert(id).inserted {
            ordered.append(id)
        }
        ordered += candidates.filter { !seen.contains($0) }

        // Pinned tabs are shown even when the mode doesn't list them, so the bar
        // can never be empty and Settings is always reachable.
        return unique(pinnedFirst) + ordered + unique(pinnedLast.filter { !pinnedFirst.contains($0) })
    }

    /// The tabs a user can reorder or toggle: available, not pinned, in the
    /// order the bar shows them (hidden ones keep their ordered position).
    public static func customizable<ID: Hashable>(
        available: [ID],
        pinnedFirst: [ID] = [],
        pinnedLast: [ID] = [],
        order: [ID] = []
    ) -> [ID] {
        let all = resolve(available: available, pinnedFirst: pinnedFirst, pinnedLast: pinnedLast, order: order)
        let pinned = Set(pinnedFirst).union(pinnedLast)
        return all.filter { !pinned.contains($0) }
    }

    /// Merges a new order of the visible-in-settings tabs into the stored one,
    /// keeping stored entries for tabs not currently listed (other modes).
    public static func merged<ID: Hashable>(newOrder: [ID], into stored: [ID]) -> [ID] {
        let listed = Set(newOrder)
        return unique(newOrder + stored.filter { !listed.contains($0) })
    }

    // MARK: - Persistence (comma-separated identifiers in AppStorage)

    public static func parse(_ raw: String) -> [String] {
        unique(raw.split(separator: ",").map(String.init).filter { !$0.isEmpty })
    }

    public static func encode(_ ids: [String]) -> String {
        unique(ids).joined(separator: ",")
    }

    private static func unique<ID: Hashable>(_ ids: [ID]) -> [ID] {
        var seen = Set<ID>()
        return ids.filter { seen.insert($0).inserted }
    }
}

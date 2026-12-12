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
    ///   - required: tabs that cannot be hidden but can be reordered (Settings).
    ///     By default they come after everything else.
    ///   - hidden: tabs the user turned off. Ignored for pinned and required tabs.
    ///   - order: the user's preferred order. Unknown, hidden or pinned ids
    ///     are skipped; available tabs it doesn't mention keep their default
    ///     order after the mentioned ones, except that they go before a required
    ///     tab the order ends with, so a tab left last stays last.
    /// - Returns: never empty unless `available` and both other lists are.
    public static func resolve<ID: Hashable>(
        available: [ID],
        pinnedFirst: [ID] = [],
        required: [ID] = [],
        hidden: Set<ID> = [],
        order: [ID] = []
    ) -> [ID] {
        let first = unique(pinnedFirst)
        let firstSet = Set(first)
        let requiredSet = Set(required)

        // Required tabs are shown even when the mode doesn't list them, so
        // Settings is always reachable.
        let optional = available.filter { !requiredSet.contains($0) && !hidden.contains($0) }
        let candidates = unique(optional + required).filter { !firstSet.contains($0) }
        let candidateSet = Set(candidates)

        var seen = Set<ID>()
        var ordered: [ID] = []
        for id in order where candidateSet.contains(id) && seen.insert(id).inserted {
            ordered.append(id)
        }
        let unmentioned = candidates.filter { !seen.contains($0) }
        let insertion = (ordered.lastIndex { !requiredSet.contains($0) }).map { $0 + 1 } ?? 0
        if insertion < ordered.count {
            ordered.insert(contentsOf: unmentioned, at: insertion)
        } else {
            ordered += unmentioned
        }

        return first + ordered
    }

    /// The tabs a user can reorder: available or required, not pinned first, in
    /// the order the bar shows them (hidden ones keep their ordered position).
    public static func customizable<ID: Hashable>(
        available: [ID],
        pinnedFirst: [ID] = [],
        required: [ID] = [],
        order: [ID] = []
    ) -> [ID] {
        let all = resolve(available: available, pinnedFirst: pinnedFirst, required: required, order: order)
        let pinned = Set(pinnedFirst)
        return all.filter { !pinned.contains($0) }
    }

    /// Merges a new order of the visible-in-settings tabs into the stored one,
    /// keeping stored entries for tabs not currently listed (other modes).
    /// A `keepingLast` tab that ends the new order also ends the result, so
    /// other modes' tabs don't end up after it.
    public static func merged<ID: Hashable>(newOrder: [ID], into stored: [ID], keepingLast: [ID] = []) -> [ID] {
        let listed = Set(newOrder)
        var result = unique(newOrder + stored.filter { !listed.contains($0) })
        if let last = newOrder.last, keepingLast.contains(last) {
            result.removeAll { $0 == last }
            result.append(last)
        }
        return result
    }

    /// Splits resolved tabs into those on the bar and those behind "More".
    /// Up to `capacity` tabs all fit; beyond that, More takes the last slot.
    public static func split<ID>(_ tabs: [ID], capacity: Int = 5) -> (bar: [ID], overflow: [ID]) {
        guard tabs.count > capacity else { return (tabs, []) }
        let visible = max(0, capacity - 1)
        return (Array(tabs.prefix(visible)), Array(tabs.dropFirst(visible)))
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

import Foundation
import Testing
@testable import NestieCore

@Suite("TabLayout")
struct TabLayoutTests {
    private let available = ["today", "contractions", "bp", "appointments", "settings"]

    private func resolve(hidden: Set<String> = [], order: [String] = []) -> [String] {
        TabLayout.resolve(
            available: available,
            pinnedFirst: ["today"],
            pinnedLast: ["settings"],
            hidden: hidden,
            order: order
        )
    }

    @Test func defaultsShowEverythingInDefaultOrder() {
        #expect(resolve() == ["today", "contractions", "bp", "appointments", "settings"])
    }

    @Test func hiddenTabsAreRemoved() {
        #expect(resolve(hidden: ["bp"]) == ["today", "contractions", "appointments", "settings"])
    }

    @Test func pinnedTabsCannotBeHidden() {
        #expect(resolve(hidden: ["today", "settings", "bp"]) == ["today", "contractions", "appointments", "settings"])
    }

    @Test func hidingEverythingCustomizableLeavesPinnedTabs() {
        let result = resolve(hidden: ["contractions", "bp", "appointments"])
        #expect(result == ["today", "settings"])
    }

    @Test func pinnedTabsStayEvenWhenModeDoesNotListThem() {
        let result = TabLayout.resolve(available: ["contractions"], pinnedFirst: ["today"], pinnedLast: ["settings"], hidden: ["contractions"])
        #expect(result == ["today", "settings"])
    }

    @Test func orderReordersCustomizableTabs() {
        #expect(resolve(order: ["appointments", "bp", "contractions"]) == ["today", "appointments", "bp", "contractions", "settings"])
    }

    @Test func orderCannotMovePinnedTabs() {
        #expect(resolve(order: ["settings", "bp", "today"]) == ["today", "bp", "contractions", "appointments", "settings"])
    }

    @Test func unmentionedTabsFollowInDefaultOrder() {
        #expect(resolve(order: ["appointments"]) == ["today", "appointments", "contractions", "bp", "settings"])
    }

    @Test func unknownAndDuplicateOrderEntriesAreIgnored() {
        #expect(resolve(order: ["ghost", "bp", "bp", "contractions"]) == ["today", "bp", "contractions", "appointments", "settings"])
    }

    @Test func orderedButHiddenTabsStayHidden() {
        #expect(resolve(hidden: ["bp"], order: ["bp", "appointments"]) == ["today", "appointments", "contractions", "settings"])
    }

    @Test func customizableKeepsHiddenTabsAtTheirOrderedPosition() {
        let list = TabLayout.customizable(available: available, pinnedFirst: ["today"], pinnedLast: ["settings"], order: ["bp"])
        #expect(list == ["bp", "contractions", "appointments"])
    }

    @Test func mergedKeepsEntriesForTabsNotListed() {
        let merged = TabLayout.merged(newOrder: ["b", "a"], into: ["x", "a", "b", "y"])
        #expect(merged == ["b", "a", "x", "y"])
    }

    @Test func persistenceRoundTripsAndDropsJunk() {
        #expect(TabLayout.parse("") == [])
        #expect(TabLayout.parse("a,,b,a") == ["a", "b"])
        #expect(TabLayout.encode(["a", "b", "a"]) == "a,b")
        #expect(TabLayout.parse(TabLayout.encode(["feed", "sleep"])) == ["feed", "sleep"])
    }
}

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
            required: ["settings"],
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

    @Test func pinnedAndRequiredTabsCannotBeHidden() {
        #expect(resolve(hidden: ["today", "settings", "bp"]) == ["today", "contractions", "appointments", "settings"])
    }

    @Test func hidingEverythingLeavesPinnedAndRequiredTabs() {
        let result = resolve(hidden: ["contractions", "bp", "appointments"])
        #expect(result == ["today", "settings"])
    }

    @Test func pinnedAndRequiredTabsStayEvenWhenModeDoesNotListThem() {
        let result = TabLayout.resolve(available: ["contractions"], pinnedFirst: ["today"], required: ["settings"], hidden: ["contractions"])
        #expect(result == ["today", "settings"])
    }

    @Test func orderReordersCustomizableTabs() {
        #expect(resolve(order: ["appointments", "bp", "contractions"]) == ["today", "appointments", "bp", "contractions", "settings"])
    }

    @Test func orderCannotMovePinnedFirstTabs() {
        #expect(resolve(order: ["bp", "today"]) == ["today", "bp", "contractions", "appointments", "settings"])
    }

    @Test func orderCanMoveARequiredTab() {
        #expect(resolve(order: ["bp", "settings", "contractions", "appointments"]) == ["today", "bp", "settings", "contractions", "appointments"])
    }

    @Test func movedRequiredTabStillCannotBeHidden() {
        let result = resolve(hidden: ["settings"], order: ["settings", "bp"])
        #expect(result == ["today", "settings", "bp", "contractions", "appointments"])
    }

    @Test func tabsNewToTheOrderGoBeforeARequiredTabLeftLast() {
        #expect(resolve(order: ["bp", "settings"]) == ["today", "bp", "contractions", "appointments", "settings"])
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
        let list = TabLayout.customizable(available: available, pinnedFirst: ["today"], required: ["settings"], order: ["bp"])
        #expect(list == ["bp", "contractions", "appointments", "settings"])
    }

    @Test func mergedKeepsEntriesForTabsNotListed() {
        let merged = TabLayout.merged(newOrder: ["b", "a"], into: ["x", "a", "b", "y"])
        #expect(merged == ["b", "a", "x", "y"])
    }

    @Test func mergedKeepsARequiredTabLastAcrossModes() {
        let merged = TabLayout.merged(newOrder: ["b", "s"], into: ["x", "s"], keepingLast: ["s"])
        #expect(merged == ["b", "x", "s"])
    }

    @Test func mergedLeavesAMovedRequiredTabInPlace() {
        let merged = TabLayout.merged(newOrder: ["s", "b"], into: ["x"], keepingLast: ["s"])
        #expect(merged == ["s", "b", "x"])
    }

    @Test func splitKeepsFiveTabsOnTheBar() {
        let split = TabLayout.split(["a", "b", "c", "d", "e"])
        #expect(split.bar == ["a", "b", "c", "d", "e"])
        #expect(split.overflow.isEmpty)
    }

    @Test func splitMovesTheFifthOnwardBehindMore() {
        let split = TabLayout.split(["a", "b", "c", "d", "e", "f"])
        #expect(split.bar == ["a", "b", "c", "d"])
        #expect(split.overflow == ["e", "f"])
    }

    @Test func persistenceRoundTripsAndDropsJunk() {
        #expect(TabLayout.parse("") == [])
        #expect(TabLayout.parse("a,,b,a") == ["a", "b"])
        #expect(TabLayout.encode(["a", "b", "a"]) == "a,b")
        #expect(TabLayout.parse(TabLayout.encode(["feed", "sleep"])) == ["feed", "sleep"])
    }
}

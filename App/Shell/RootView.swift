import NestieCore
import SwiftUI

struct RootView: View {
    /// Set to true (or wire to a debug setting) to see placeholder tabs.
    var showsUnavailableTabs = false

    @AppStorage(AppMode.storageKey) private var mode: AppMode = .default
    @AppStorage(AppTab.hiddenStorageKey) private var hiddenRaw = ""
    @AppStorage(AppTab.orderStorageKey) private var orderRaw = ""
    /// An `AppTab` raw value, or `moreTag`.
    @SceneStorage("selectedTab") private var selection = AppTab.today.rawValue
    @State private var morePath: [Route] = []
    @State private var settingsPath: [Route] = []
    @State private var showsSplash = true
    /// A tab opened from Today while it is hidden from the bar.
    @State private var presentedTab: AppTab?

    private var tabs: [AppTab] {
        AppTab.visibleTabs(mode: mode, hiddenRaw: hiddenRaw, orderRaw: orderRaw, includeUnavailable: showsUnavailableTabs)
    }

    private static let moreTag = "more"

    private var layout: (bar: [AppTab], overflow: [AppTab]) { TabLayout.split(tabs) }

    /// Switches to the tab (through More if it overflows), or shows it as a
    /// sheet when the user hid it (Today still shows its cards and timers).
    private func open(_ tab: AppTab) {
        if layout.bar.contains(tab) {
            selection = tab.rawValue
        } else if layout.overflow.contains(tab) {
            morePath = [.tab(tab)]
            selection = Self.moreTag
        } else {
            presentedTab = tab
        }
    }

    /// Keeps the user on the same screen when the tab they are on moves between
    /// the bar and More, and falls back to the first tab when it is gone.
    private func followSelection() {
        let (bar, overflow) = layout
        var openInMore: AppTab?
        if case .tab(let tab) = morePath.first { openInMore = tab }

        if selection == Self.moreTag {
            if let tab = openInMore, bar.contains(tab) {
                if tab == .settings { settingsPath = Array(morePath.dropFirst()) }
                selection = tab.rawValue
                morePath = []
            } else if overflow.isEmpty {
                selection = bar.first?.rawValue ?? AppTab.today.rawValue
                morePath = []
            } else if let tab = openInMore, !overflow.contains(tab) {
                morePath = []
            }
        } else {
            if let tab = openInMore, !overflow.contains(tab) { morePath = [] }
            guard let tab = AppTab(rawValue: selection), !bar.contains(tab) else { return }
            if overflow.contains(tab) {
                morePath = [.tab(tab)] + (tab == .settings ? settingsPath : [])
                settingsPath = []
                selection = Self.moreTag
            } else {
                selection = bar.first?.rawValue ?? AppTab.today.rawValue
            }
        }
    }

    /// Today is the one tab that needs to switch tabs itself.
    @ViewBuilder
    private func content(for tab: AppTab) -> some View {
        if tab == .today {
            TodayView(open: open)
        } else {
            tab.content
        }
    }

    var body: some View {
        ZStack {
            TabView(selection: $selection) {
                ForEach(layout.bar) { tab in
                    content(for: tab)
                        .tabItem { Label(tab.title, systemImage: tab.systemImage) }
                        .tag(tab.rawValue)
                }
                if !layout.overflow.isEmpty {
                    MoreView(tabs: layout.overflow, path: $morePath)
                        .tabItem { Label("More", systemImage: "ellipsis") }
                        .tag(Self.moreTag)
                }
            }
            .environment(\.settingsPath, $settingsPath)
            if showsSplash {
                SplashView { showsSplash = false }
                    .transition(.identity)
                    .zIndex(1)
            }
        }
        .sheet(item: $presentedTab) { tab in
            tab.content
                .presentationDragIndicator(.visible)
        }
        // Mode, visibility and order changes can move or remove the selected tab.
        // Also runs at launch, for a restored tab that now sits under More.
        .onChange(of: tabs, initial: true) { followSelection() }
    }
}

#Preview {
    RootView(showsUnavailableTabs: true)
        .modelContainer(PreviewData.container())
}

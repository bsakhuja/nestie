import NestieCore
import SwiftUI

struct RootView: View {
    /// Set to true (or wire to a debug setting) to see placeholder tabs.
    var showsUnavailableTabs = false

    @AppStorage(AppMode.storageKey) private var mode: AppMode = .default
    @AppStorage(AppTab.hiddenStorageKey) private var hiddenRaw = ""
    @AppStorage(AppTab.orderStorageKey) private var orderRaw = ""
    @SceneStorage("selectedTab") private var selection: AppTab = .today
    @State private var showsSplash = true
    /// A tab opened from Today while it is hidden from the bar.
    @State private var presentedTab: AppTab?

    private var tabs: [AppTab] {
        AppTab.visibleTabs(mode: mode, hiddenRaw: hiddenRaw, orderRaw: orderRaw, includeUnavailable: showsUnavailableTabs)
    }

    /// Switches to the tab, or shows it as a sheet when the user hid it from
    /// the bar (Today still shows its cards and running timers).
    private func open(_ tab: AppTab) {
        if tabs.contains(tab) { selection = tab } else { presentedTab = tab }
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
                ForEach(tabs) { tab in
                    content(for: tab)
                        .tabItem { Label(tab.title, systemImage: tab.systemImage) }
                        .tag(tab)
                }
            }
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
        // A mode switch or a hidden tab can remove the selected tab; fall back to the first one.
        .onChange(of: tabs) {
            if !tabs.contains(selection), let first = tabs.first { selection = first }
        }
    }
}

#Preview {
    RootView(showsUnavailableTabs: true)
        .modelContainer(PreviewData.container())
}

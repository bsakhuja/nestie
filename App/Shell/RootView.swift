import NestieCore
import SwiftUI

struct RootView: View {
    /// Set to true (or wire to a debug setting) to see placeholder tabs.
    var showsUnavailableTabs = false

    @AppStorage(AppMode.storageKey) private var mode: AppMode = .default
    @SceneStorage("selectedTab") private var selection: AppTab = .today
    @State private var showsSplash = true

    private var tabs: [AppTab] {
        AppTab.allCases.filter { ($0.isAvailable || showsUnavailableTabs) && $0.isVisible(in: mode) }
    }

    /// Today is the one tab that needs to switch tabs itself.
    @ViewBuilder
    private func content(for tab: AppTab) -> some View {
        if tab == .today {
            TodayView(open: { selection = $0 })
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
        // A mode switch can hide the selected tab; fall back to the first one.
        .onChange(of: mode) {
            if !tabs.contains(selection), let first = tabs.first { selection = first }
        }
    }
}

#Preview {
    RootView(showsUnavailableTabs: true)
        .modelContainer(PreviewData.container())
}

import SwiftUI

struct RootView: View {
    /// Set to true (or wire to a debug setting) to see placeholder tabs.
    var showsUnavailableTabs = false

    @SceneStorage("selectedTab") private var selection: AppTab = .contractions

    private var tabs: [AppTab] {
        AppTab.allCases.filter { $0.isAvailable || showsUnavailableTabs }
    }

    var body: some View {
        TabView(selection: $selection) {
            ForEach(tabs) { tab in
                tab.content
                    .tabItem { Label(tab.title, systemImage: tab.systemImage) }
                    .tag(tab)
            }
        }
    }
}

#Preview {
    RootView(showsUnavailableTabs: true)
        .modelContainer(PreviewData.container())
}

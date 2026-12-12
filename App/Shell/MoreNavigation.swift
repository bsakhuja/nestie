import SwiftUI

/// The system's "More" tab wraps each overflow tab in its own navigation
/// controller, which stacks a second nav bar on top of the tab's own stack.
/// The app draws its own More tab instead: one stack that the overflow tabs
/// are pushed onto.
enum Route: Hashable {
    case tab(AppTab)
    case tabSettings
}

extension EnvironmentValues {
    private struct EmbeddedKey: EnvironmentKey {
        static let defaultValue = false
    }

    private struct SettingsPathKey: EnvironmentKey {
        static let defaultValue: Binding<[Route]>? = nil
    }

    /// True for a tab pushed from More, which must not add its own stack.
    var isEmbeddedInNavigationStack: Bool {
        get { self[EmbeddedKey.self] }
        set { self[EmbeddedKey.self] = newValue }
    }

    /// The Settings tab's stack, held by `RootView` so the screen survives
    /// Settings moving between the bar and More.
    var settingsPath: Binding<[Route]>? {
        get { self[SettingsPathKey.self] }
        set { self[SettingsPathKey.self] = newValue }
    }
}

/// The root stack of a tab, skipped when the tab is already inside one.
struct NavigationRoot<Content: View>: View {
    var path: Binding<[Route]>?
    @ViewBuilder let content: Content

    @Environment(\.isEmbeddedInNavigationStack) private var isEmbedded
    @State private var localPath: [Route] = []

    var body: some View {
        if isEmbedded {
            content
        } else {
            NavigationStack(path: path ?? $localPath) {
                content.routeDestinations()
            }
        }
    }
}

extension View {
    /// Declared once at the root of each stack.
    func routeDestinations() -> some View {
        navigationDestination(for: Route.self) { route in
            switch route {
            case .tab(let tab):
                tab.content.environment(\.isEmbeddedInNavigationStack, true)
            case .tabSettings:
                TabsSettingsView()
            }
        }
    }
}

struct MoreView: View {
    let tabs: [AppTab]
    @Binding var path: [Route]

    var body: some View {
        NavigationStack(path: $path) {
            List(tabs) { tab in
                NavigationLink(value: Route.tab(tab)) {
                    Label(tab.title, systemImage: tab.systemImage)
                }
            }
            .navigationTitle("More")
            .routeDestinations()
        }
    }
}

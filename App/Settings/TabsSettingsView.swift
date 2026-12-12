import NestieCore
import SwiftUI

/// Per-tab visibility and order, layered on top of the mode: the mode decides
/// which tabs exist, these settings hide or reorder them within that.
/// Device-local (AppStorage); intentionally not part of partner sync.
struct TabsSettingsView: View {
    @AppStorage(AppMode.storageKey) private var mode: AppMode = .default
    @AppStorage(AppTab.hiddenStorageKey) private var hiddenRaw = ""
    @AppStorage(AppTab.orderStorageKey) private var orderRaw = ""

    private var hidden: Set<AppTab> { Set(AppTab.decode(hiddenRaw)) }

    /// Tabs the user can reorder, in bar order.
    private var customizable: [AppTab] {
        TabLayout.customizable(
            available: AppTab.availableTabs(mode: mode),
            pinnedFirst: AppTab.pinnedFirst,
            required: AppTab.required,
            order: AppTab.decode(orderRaw)
        )
    }

    private func binding(for tab: AppTab) -> Binding<Bool> {
        Binding(
            get: { !hidden.contains(tab) },
            set: { isOn in
                var set = hidden
                if isOn { set.remove(tab) } else { set.insert(tab) }
                hiddenRaw = AppTab.encode(AppTab.allCases.filter(set.contains))
            }
        )
    }

    private func move(from source: IndexSet, to destination: Int) {
        var list = customizable
        list.move(fromOffsets: source, toOffset: destination)
        let merged = TabLayout.merged(newOrder: list, into: AppTab.decode(orderRaw), keepingLast: AppTab.required)
        orderRaw = AppTab.encode(merged)
    }

    var body: some View {
        List {
            Section {
                ForEach(AppTab.pinnedFirst) { alwaysShownRow($0).moveDisabled(true) }
            }

            Section {
                ForEach(customizable) { tab in
                    if tab.isRequired {
                        alwaysShownRow(tab)
                    } else {
                        Toggle(isOn: binding(for: tab)) {
                            Label(tab.title, systemImage: tab.systemImage)
                        }
                    }
                }
                .onMove(perform: move)
            } header: {
                Text("\(mode.title) tabs")
            } footer: {
                Text("Hiding a tab never removes its data, and Today still shows its cards and running timers. Tabs for other modes appear when you switch modes. Tap Edit to reorder, including where Settings sits. With more than five tabs, the extras go under More, so put the ones you use most first.")
            }

            Section {
                Button("Reset to default", role: .destructive) {
                    hiddenRaw = ""
                    orderRaw = ""
                }
                .disabled(hiddenRaw.isEmpty && orderRaw.isEmpty)
            }
        }
        .navigationTitle("Tabs")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { EditButton() }
    }

    private func alwaysShownRow(_ tab: AppTab) -> some View {
        LabeledContent {
            Text("Always shown").foregroundStyle(.secondary)
        } label: {
            Label(tab.title, systemImage: tab.systemImage)
        }
    }
}

#Preview { NavigationStack { TabsSettingsView() } }

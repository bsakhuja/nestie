import NestieCore
import SwiftUI

extension VolumeUnit {
    /// AppStorage key for the bottle volume display unit.
    static let storageKey = "volumeUnit"
}

extension AppMode {
    /// AppStorage key for the persisted mode.
    static let storageKey = "appMode"

    var summary: String {
        switch self {
        case .pregnancy: "Contractions, appointments and symptoms."
        case .afterBirth: "Feeds, diapers, sleep, milestones and appointments."
        case .both: "Everything. Switching modes only changes which tabs are shown; no data is removed."
        }
    }
}

struct SettingsView: View {
    @AppStorage(AppMode.storageKey) private var mode: AppMode = .default
    @AppStorage(VolumeUnit.storageKey) private var volumeUnit: VolumeUnit = .default(for: .current)

    @Environment(\.settingsPath) private var path

    var body: some View {
        NavigationRoot(path: path) {
            Form {
                Section {
                    Picker("Mode", selection: $mode) {
                        ForEach(AppMode.allCases) { Text($0.title).tag($0) }
                    }
                    .pickerStyle(.inline)
                    .labelsHidden()
                } header: {
                    Text("Focus")
                } footer: {
                    Text(mode.summary)
                }

                Section {
                    NavigationLink("Tabs", value: Route.tabSettings)
                } footer: {
                    Text("Choose which tabs appear in the tab bar and in what order.")
                }

                Section {
                    Picker("Bottle amounts", selection: $volumeUnit) {
                        ForEach(VolumeUnit.allCases) { Text($0.title).tag($0) }
                    }
                } header: {
                    Text("Feeding")
                } footer: {
                    Text("Amounts are stored in milliliters, so switching units never changes logged data.")
                }

                PartnerSyncSection()

                #if DEBUG
                DebugMenuSection()
                #endif

                AboutSection()
            }
            .navigationTitle("Settings")
        }
    }
}

#Preview { SettingsView() }

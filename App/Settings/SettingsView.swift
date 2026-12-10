import NestieCore
import SwiftUI

extension AppMode {
    /// AppStorage key for the persisted mode.
    static let storageKey = "appMode"

    var summary: String {
        switch self {
        case .pregnancy: "Contractions, appointments and symptoms."
        case .afterBirth: "Feeds, sleep, milestones and appointments."
        case .both: "Everything. Switching modes only changes which tabs are shown; no data is removed."
        }
    }
}

struct SettingsView: View {
    @AppStorage(AppMode.storageKey) private var mode: AppMode = .default

    var body: some View {
        NavigationStack {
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
            }
            .navigationTitle("Settings")
        }
    }
}

#Preview { SettingsView() }

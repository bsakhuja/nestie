import SwiftUI

extension Bundle {
    var displayName: String {
        (object(forInfoDictionaryKey: "CFBundleDisplayName") as? String)
            ?? (object(forInfoDictionaryKey: "CFBundleName") as? String)
            ?? "Nestie"
    }

    /// Marketing version, e.g. "0.1.0".
    var shortVersion: String {
        object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "–"
    }

    /// Build number, e.g. "1".
    var buildNumber: String {
        object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "–"
    }
}

/// About rows embedded in `SettingsView`.
struct AboutSection: View {
    private let bundle = Bundle.main

    var body: some View {
        Section {
            LabeledContent("App", value: bundle.displayName)
            LabeledContent("Version", value: "\(bundle.shortVersion) (\(bundle.buildNumber))")
                .textSelection(.enabled)
            NavigationLink("Disclaimers") { DisclaimersView() }
        } header: {
            Text("About")
        } footer: {
            Text("A private tracker for pregnancy and your baby's first months. \(Disclaimers.privacy)")
        }
    }
}

struct DisclaimersView: View {
    var body: some View {
        List {
            ForEach(Disclaimers.items) { item in
                Section(item.title) {
                    Text(item.body)
                        .font(.body)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .navigationTitle("Disclaimers")
        .navigationBarTitleDisplayMode(.inline)
    }
}

#Preview { NavigationStack { DisclaimersView() } }

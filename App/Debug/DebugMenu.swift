#if DEBUG
import NestieCore
import SwiftData
import SwiftUI

/// Settings row that opens the debug menu. Compiled out of Release.
struct DebugMenuSection: View {
    var body: some View {
        Section {
            NavigationLink("Debug menu") { DebugMenuView() }
        } header: {
            Text("Debug")
        } footer: {
            Text("Mock data and app-state tools. Debug builds only.")
        }
    }
}

struct DebugMenuView: View {
    @Environment(\.modelContext) private var context
    @AppStorage(AppMode.storageKey) private var mode: AppMode = .default
    @State private var counts: [DebugData.Count] = []
    @State private var pendingAdd: DebugData.Preset?
    @State private var confirmDeleteAll = false
    @State private var message: String?

    private var syncIsOn: Bool { SyncSettings.isEnabled }
    private var usesInMemoryStore: Bool { ProcessInfo.processInfo.arguments.contains("-inMemoryStore") }

    var body: some View {
        Form {
            Section {
                ForEach(DebugData.Preset.allCases) { preset in
                    Button(preset.title) { request(preset) }
                }
            } header: {
                Text("Add mock data")
            } footer: {
                if syncIsOn {
                    Text("Turn off iCloud sync in Settings first. Mock entries would upload to your real iCloud and your partner's phone.")
                        .foregroundStyle(.orange)
                } else {
                    Text("Adds on top of what's there. New entries are tagged \"\(DebugData.mockTag)\" so you can remove just them.")
                }
            }
            .disabled(syncIsOn)

            Section("Clean up") {
                Button("Remove mock data") { removeMock() }
                Button("Delete ALL data", role: .destructive) { confirmDeleteAll = true }
                    .disabled(syncIsOn)
            }

            Section {
                Picker("Mode", selection: $mode) {
                    ForEach(AppMode.allCases) { Text($0.title).tag($0) }
                }
            } header: {
                Text("App")
            } footer: {
                Text("Same as Settings, here for quick switching while testing screens.")
            }

            Section("Stored entries (mock)") {
                ForEach(counts) { count in
                    LabeledContent(count.name, value: "\(count.total) (\(count.mock))")
                }
            }

            if let message {
                Section { Text(message).foregroundStyle(.secondary) }
            }
        }
        .navigationTitle("Debug menu")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear(perform: refresh)
        .confirmationDialog(
            "Add mock data to this device?",
            isPresented: Binding(get: { pendingAdd != nil }, set: { if !$0 { pendingAdd = nil } }),
            titleVisibility: .visible,
            presenting: pendingAdd
        ) { preset in
            Button("Add \(preset.title)") { add(preset) }
        } message: { _ in
            Text("This is your on-device store, not a throwaway one. Mock entries are tagged and can be removed with Remove mock data.")
        }
        .confirmationDialog(
            "Delete all entries?",
            isPresented: $confirmDeleteAll,
            titleVisibility: .visible
        ) {
            Button("Delete everything", role: .destructive) {
                DebugData.deleteAll(in: context)
                message = "Deleted all entries."
                refresh()
            }
        } message: {
            Text("Removes every contraction, feed, diaper, sleep and blood pressure entry from this device. This can't be undone.")
        }
    }

    private func request(_ preset: DebugData.Preset) {
        if usesInMemoryStore {
            add(preset)
        } else {
            pendingAdd = preset
        }
    }

    private func add(_ preset: DebugData.Preset) {
        DebugData.add(preset, to: context)
        message = "Added: \(preset.title)."
        refresh()
    }

    private func removeMock() {
        let removed = DebugData.removeMock(in: context)
        message = "Removed \(removed) mock entries."
        refresh()
    }

    private func refresh() {
        counts = DebugData.counts(in: context)
    }
}

/// Seeds and cleans mock data. The scenarios themselves live in
/// `PreviewData`, the one place to extend when a new model ships.
@MainActor
enum DebugData {
    /// `loggedBy` on tagged rows. Blood pressure has no such field, so it is
    /// tagged through `note` instead.
    static let mockTag = "Mock"
    static let bloodPressureTag = "[mock]"

    enum Preset: String, CaseIterable, Identifiable {
        case laborInProgress, laborPatternMet, feeding, nursingNow, sleep, napping, bloodPressure, heavyHistory, everything

        var id: String { rawValue }

        var title: String {
            switch self {
            case .laborInProgress: "Contractions: labor in progress"
            case .laborPatternMet: "Contractions: 5-1-1 met"
            case .feeding: "Feeds and diapers: two days"
            case .nursingNow: "Feeds: nursing timer running"
            case .sleep: "Sleep: three days"
            case .napping: "Sleep: nap running"
            case .bloodPressure: "Blood pressure: two weeks, high pair"
            case .heavyHistory: "Heavy history: eight weeks of everything"
            case .everything: "Everything, with timers running"
            }
        }

        var scenarios: [PreviewData.Scenario] {
            switch self {
            case .laborInProgress: [.inProgress]
            case .laborPatternMet: [.patternMet]
            case .feeding: [.feeding]
            case .nursingNow: [.nursing]
            case .sleep: [.sleep]
            case .napping: [.sleeping]
            case .bloodPressure: [.bloodPressure]
            case .heavyHistory: [.heavyHistory]
            case .everything: [.inProgress, .nursing, .sleeping, .bloodPressure]
            }
        }
    }

    struct Count: Identifiable {
        var name: String
        var total: Int
        var mock: Int
        var id: String { name }
    }

    static func add(_ preset: Preset, to context: ModelContext, now: Date = .now) {
        let before = existingIDs(in: context)
        for scenario in preset.scenarios {
            PreviewData.seed(into: context, scenario: scenario, now: now)
        }
        tagNewRows(in: context, excluding: before)
    }

    /// Deletes tagged rows, then any labor session left with no contractions.
    @discardableResult
    static func removeMock(in context: ModelContext) -> Int {
        var removed = 0
        for row in fetch(Contraction.self, context) where row.loggedBy == mockTag { context.delete(row); removed += 1 }
        for row in fetch(Feed.self, context) where row.loggedBy == mockTag { context.delete(row); removed += 1 }
        for row in fetch(Diaper.self, context) where row.loggedBy == mockTag { context.delete(row); removed += 1 }
        for row in fetch(Sleep.self, context) where row.loggedBy == mockTag { context.delete(row); removed += 1 }
        for row in fetch(BloodPressureReading.self, context) where row.note == bloodPressureTag { context.delete(row); removed += 1 }
        try? context.save()
        for session in fetch(LaborSession.self, context) where (session.contractions ?? []).isEmpty {
            context.delete(session)
        }
        try? context.save()
        return removed
    }

    static func deleteAll(in context: ModelContext) {
        for row in fetch(Contraction.self, context) { context.delete(row) }
        for row in fetch(LaborSession.self, context) { context.delete(row) }
        for row in fetch(Feed.self, context) { context.delete(row) }
        for row in fetch(Diaper.self, context) { context.delete(row) }
        for row in fetch(Sleep.self, context) { context.delete(row) }
        for row in fetch(BloodPressureReading.self, context) { context.delete(row) }
        try? context.save()
    }

    static func counts(in context: ModelContext) -> [Count] {
        let contractions = fetch(Contraction.self, context)
        let feeds = fetch(Feed.self, context)
        let diapers = fetch(Diaper.self, context)
        let sleeps = fetch(Sleep.self, context)
        let readings = fetch(BloodPressureReading.self, context)
        return [
            Count(name: "Contractions", total: contractions.count, mock: contractions.filter { $0.loggedBy == mockTag }.count),
            Count(name: "Feeds", total: feeds.count, mock: feeds.filter { $0.loggedBy == mockTag }.count),
            Count(name: "Diapers", total: diapers.count, mock: diapers.filter { $0.loggedBy == mockTag }.count),
            Count(name: "Sleeps", total: sleeps.count, mock: sleeps.filter { $0.loggedBy == mockTag }.count),
            Count(name: "Blood pressure", total: readings.count, mock: readings.filter { $0.note == bloodPressureTag }.count),
        ]
    }

    // MARK: - Private

    private static func fetch<M: PersistentModel>(_ type: M.Type, _ context: ModelContext) -> [M] {
        (try? context.fetch(FetchDescriptor<M>())) ?? []
    }

    private static func existingIDs(in context: ModelContext) -> Set<UUID> {
        var ids = Set<UUID>()
        for row in fetch(Contraction.self, context) { ids.insert(row.id) }
        for row in fetch(Feed.self, context) { ids.insert(row.id) }
        for row in fetch(Diaper.self, context) { ids.insert(row.id) }
        for row in fetch(Sleep.self, context) { ids.insert(row.id) }
        for row in fetch(BloodPressureReading.self, context) { ids.insert(row.id) }
        return ids
    }

    private static func tagNewRows(in context: ModelContext, excluding before: Set<UUID>) {
        for row in fetch(Contraction.self, context) where !before.contains(row.id) { row.loggedBy = mockTag }
        for row in fetch(Feed.self, context) where !before.contains(row.id) { row.loggedBy = mockTag }
        for row in fetch(Diaper.self, context) where !before.contains(row.id) { row.loggedBy = mockTag }
        for row in fetch(Sleep.self, context) where !before.contains(row.id) { row.loggedBy = mockTag }
        for row in fetch(BloodPressureReading.self, context) where !before.contains(row.id) { row.note = bloodPressureTag }
        try? context.save()
    }
}
#endif

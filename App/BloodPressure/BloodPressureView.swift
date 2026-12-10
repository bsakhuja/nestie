import NestieCore
import SwiftData
import SwiftUI

/// Blood pressure: latest reading with a plain-language read and
/// recommendations, a 7/30 day trend, day-grouped history, and an optional
/// Apple Health mirror. General guidance only; see `BPThreshold`.
struct BloodPressureView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.clock) private var clock

    @Query(sort: \BloodPressureReading.measuredAt, order: .reverse) private var readings: [BloodPressureReading]

    @AppStorage(BloodPressureStore.healthSyncKey) private var healthSync = false
    @State private var trendDays = 7
    @State private var editing: BloodPressureReading?
    @State private var isAdding = false
    @State private var logCount = 0
    @State private var healthMessage: String?

    private var store: BloodPressureStore { BloodPressureStore(context: context, clock: clock) }
    private var records: [BPRecord] { readings.map(\.record) }

    var body: some View {
        NavigationStack {
            List {
                latestSection
                trendSection
                historySections
                if HealthKitBloodPressure.isEnabledInBuild { healthSection }
            }
            .listStyle(.insetGrouped)
            .refreshable { await importIfEnabled() }
            .navigationTitle("Blood pressure")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { isAdding = true } label: { Label("Add Reading", systemImage: "plus") }
                }
            }
        }
        .task { await importIfEnabled() }
        .sensoryFeedback(.success, trigger: readings.count)
        .sheet(item: $editing) { reading in
            BloodPressureEditor(mode: .edit(reading), store: store, history: records, now: clock.now())
        }
        .sheet(isPresented: $isAdding) {
            BloodPressureEditor(mode: .add, store: store, history: records, now: clock.now())
        }
    }

    // MARK: Latest

    @ViewBuilder
    private var latestSection: some View {
        Section {
            if let latest = readings.first {
                let result = BPAssessor.assess(latest.record, among: records)
                VStack(alignment: .leading, spacing: 8) {
                    HStack(alignment: .firstTextBaseline) {
                        Text("\(latest.systolic)/\(latest.diastolic)")
                            .font(.largeTitle.weight(.semibold))
                            .monospacedDigit()
                        Text("mmHg").foregroundStyle(.secondary)
                        Spacer()
                        Text(latest.measuredAt.formatted(.relative(presentation: .named)))
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                    Label(result.isConfirmedHigh ? "High, repeated" : result.category.title, systemImage: result.category.symbol)
                        .font(.headline)
                        .foregroundStyle(result.category.tint)
                    Text(result.summary)
                    ForEach(result.recommendations, id: \.self) { line in
                        Label(line, systemImage: "chevron.right")
                            .labelStyle(BulletLabelStyle())
                    }
                    if result.showsWarningSymptoms {
                        Text(BPWarning.symptomSentence)
                            .font(.subheadline.weight(.medium))
                            .padding(.top, 4)
                    }
                    Text(Disclaimers.bloodPressure)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .padding(.top, 4)
                }
                .padding(.vertical, 4)
                .accessibilityElement(children: .combine)
            } else {
                Text("No readings yet. Tap + to add your first. Check as often as your provider advises.")
                    .foregroundStyle(.secondary)
            }
        } header: {
            Text("Latest")
        }
    }

    // MARK: Trend

    @ViewBuilder
    private var trendSection: some View {
        if !readings.isEmpty {
            Section {
                Picker("Range", selection: $trendDays) {
                    Text("7 days").tag(7)
                    Text("30 days").tag(30)
                }
                .pickerStyle(.segmented)
                TimelineView(.periodic(from: .now, by: 60)) { _ in
                    let now = clock.now()
                    VStack(alignment: .leading, spacing: 8) {
                        BloodPressureChart(records: records, days: trendDays, now: now)
                        trendTiles(now: now)
                    }
                }
            } header: {
                Text("Trend")
            } footer: {
                Text("Dashed lines mark 140 and 90, the high thresholds.")
            }
        }
    }

    @ViewBuilder
    private func trendTiles(now: Date) -> some View {
        if let summary = BPTrend.summary(records, days: trendDays, now: now) {
            TileGrid(tiles: [
                .init(title: "Average", text: "\(summary.averageSystolic)/\(summary.averageDiastolic)", spoken: "\(summary.averageSystolic) over \(summary.averageDiastolic)"),
                .init(title: "Highest top", text: "\(summary.highestSystolic)", spoken: "\(summary.highestSystolic)"),
                .init(title: "Readings", text: "\(summary.count)", spoken: "\(summary.count)"),
                .init(title: "High", text: "\(summary.highCount)", spoken: "\(summary.highCount)"),
            ])
        } else {
            Text("No readings in the last \(trendDays) days.").foregroundStyle(.secondary)
        }
    }

    // MARK: History

    @ViewBuilder
    private var historySections: some View {
        let all = records
        ForEach(DayGrouping.group(readings) { $0.measuredAt }, id: \.day) { group in
            Section {
                ForEach(group.items) { reading in
                    Button { editing = reading } label: {
                        BloodPressureRow(reading: reading, assessment: BPAssessor.assess(reading.record, among: all))
                    }
                    .tint(Color.primary)
                    .swipeActions {
                        Button(role: .destructive) { store.delete(reading) } label: {
                            Label("Delete", systemImage: "trash")
                        }
                    }
                }
            } header: {
                DayHeader(day: group.day, summary: group.items.count == 1 ? "1 reading" : "\(group.items.count) readings")
            }
        }
    }

    // MARK: Apple Health

    private var healthSection: some View {
        Section {
            Toggle("Sync with Apple Health", isOn: Binding(
                get: { healthSync },
                set: { newValue in
                    if newValue { Task { await enableHealth() } } else { healthSync = false; healthMessage = nil }
                }
            ))
            .disabled(!HealthKitBloodPressure.isAvailable)
            if let healthMessage {
                Text(healthMessage).font(.footnote).foregroundStyle(.secondary)
            }
        } header: {
            Text("Apple Health")
        } footer: {
            Text(HealthKitBloodPressure.isAvailable
                 ? "Saves readings you log to Health, and imports blood pressure from other apps and cuffs. You can change what Nestie can read in Settings › Health › Data Access."
                 : "Apple Health isn't available on this device.")
        }
    }

    private func enableHealth() async {
        healthSync = true
        do {
            let added = try await store.enableHealthSync()
            healthMessage = added == 0 ? "Connected." : "Connected. Imported \(added) reading\(added == 1 ? "" : "s")."
        } catch {
            healthSync = false
            healthMessage = "Couldn't connect to Apple Health."
        }
    }

    private func importIfEnabled() async {
        guard HealthKitBloodPressure.isEnabledInBuild, healthSync else { return }
        if let added = try? await store.importFromHealth(), added > 0 {
            healthMessage = "Imported \(added) reading\(added == 1 ? "" : "s") from Health."
        }
    }
}

/// A small bullet instead of the default icon-and-title layout.
private struct BulletLabelStyle: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text("•").foregroundStyle(.secondary)
            configuration.title
        }
    }
}

#Preview("Readings") {
    BloodPressureView()
        .modelContainer(PreviewData.container(scenario: .bloodPressure))
}

#Preview("Empty") {
    BloodPressureView()
        .modelContainer(PreviewData.container(scenario: .empty))
}

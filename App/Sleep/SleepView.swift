import NestieCore
import SwiftData
import SwiftUI

/// Sleep: a Night/Nap start button that survives app kills (elapsed time is
/// derived from the saved start), today's totals, and a day-grouped history.
struct SleepView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.clock) private var clock

    @Query(sort: \Sleep.startedAt, order: .reverse) private var sleeps: [Sleep]

    @State private var editing: Sleep?
    @State private var isAdding = false
    @State private var logCount = 0

    private static let todayRefresh: TimeInterval = 30

    private var store: SleepStore { SleepStore(context: context, clock: clock) }
    private var active: Sleep? { sleeps.first { $0.isActive } }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    TimelineView(.periodic(from: .now, by: Self.todayRefresh)) { _ in
                        todayPanel(now: clock.now())
                    }
                } header: {
                    Text("Today")
                }

                if sleeps.isEmpty {
                    Section {
                        Text("No sleep logged yet. Tap Start when baby falls asleep and Baby woke up when they wake.")
                            .foregroundStyle(.secondary)
                    }
                }

                ForEach(DayGrouping.group(sleeps) { $0.startedAt }, id: \.day) { group in
                    Section {
                        ForEach(group.items) { sleep in
                            Button { editing = sleep } label: { SleepRow(sleep: sleep) }
                                .tint(Color.primary)
                                .swipeActions {
                                    Button(role: .destructive) { store.delete(sleep) } label: {
                                        Label("Delete", systemImage: "trash")
                                    }
                                }
                        }
                    } header: {
                        DayHeader(day: group.day, summary: summary(for: group))
                    }
                }
            }
            .listStyle(.insetGrouped)
            .safeAreaInset(edge: .bottom, spacing: 0) {
                SleepQuickBar(
                    active: active,
                    suggestedKind: SleepKind.suggested(at: clock.now()),
                    onStart: { store.start($0, active: active); logCount += 1 },
                    onWake: { if let active { store.wake(active); logCount += 1 } }
                )
            }
            .navigationTitle("Sleep")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { isAdding = true } label: {
                        Label("Add Past Sleep", systemImage: "plus")
                    }
                }
            }
        }
        .sensoryFeedback(.success, trigger: logCount)
        .sheet(item: $editing) { sleep in
            SleepEditor(mode: .edit(sleep), store: store, now: clock.now())
        }
        .sheet(isPresented: $isAdding) {
            SleepEditor(mode: .add, store: store, now: clock.now())
        }
    }

    private func todayPanel(now: Date) -> some View {
        let records = sleeps.map(\.record)
        let totals = SleepDayTotals(sleeps: records, on: now, now: now)
        let status = statusTile(records, now: now)
        return TileGrid(tiles: [
            status,
            .init(
                title: "Total sleep",
                text: totals.total > 0 ? DurationFormat.short(totals.total) : "–",
                spoken: totals.total > 0 ? spokenDuration(totals.total) : "None"
            ),
            .init(title: "Naps", text: "\(totals.naps)", spoken: "\(totals.naps)"),
            .init(
                title: "Longest",
                text: totals.longestStretch > 0 ? DurationFormat.short(totals.longestStretch) : "–",
                spoken: totals.longestStretch > 0 ? spokenDuration(totals.longestStretch) : "None"
            ),
        ])
    }

    /// "Asleep for" while a sleep is running, otherwise time since the last wake.
    private func statusTile(_ records: [SleepRecord], now: Date) -> TileGrid.Tile {
        if let current = SleepHistory.current(records, now: now) {
            let length = current.duration(at: now)
            return .init(title: "Asleep for", text: DurationFormat.short(length), spoken: spokenDuration(length))
        }
        if let awake = SleepHistory.awakeFor(records, now: now) {
            return .init(title: "Awake for", text: DurationFormat.short(awake), spoken: spokenDuration(awake))
        }
        return .init(title: "Awake for", text: "–", spoken: "Unknown")
    }

    private func summary(for group: DayGroup<Sleep>) -> String {
        let now = clock.now()
        let totals = SleepDayTotals(sleeps: sleeps.map(\.record), on: group.day, now: now)
        var parts: [String] = []
        if totals.total > 0 { parts.append(DurationFormat.short(totals.total)) }
        if totals.naps > 0 { parts.append(totals.naps == 1 ? "1 nap" : "\(totals.naps) naps") }
        return parts.joined(separator: " · ")
    }
}

#Preview("Sleep history") {
    SleepView()
        .modelContainer(PreviewData.container(scenario: .sleep))
}

#Preview("Asleep now") {
    SleepView()
        .modelContainer(PreviewData.container(scenario: .sleeping))
}

#Preview("Empty") {
    SleepView()
        .modelContainer(PreviewData.container(scenario: .empty))
}

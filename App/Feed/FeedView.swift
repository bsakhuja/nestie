import NestieCore
import SwiftData
import SwiftUI

/// Feeds: today's totals, a day-grouped history, and a thumb-reach
/// quick-add bar with the live nursing timer. Diapers have their own tab.
struct FeedView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.clock) private var clock
    @AppStorage(VolumeUnit.storageKey) private var unit: VolumeUnit = .default(for: .current)

    @Query(sort: \Feed.startedAt, order: .reverse) private var feeds: [Feed]

    @State private var editing: Feed?
    @State private var isAddingFeed = false
    @State private var isLoggingBottle = false
    /// Bumped on every explicit log so the haptic fires on taps only.
    @State private var logCount = 0

    private static let todayRefresh: TimeInterval = 30

    private var store: FeedStore { FeedStore(context: context, clock: clock) }
    private var active: Feed? { feeds.first { $0.isActive && $0.kind == .breast } }
    private var lastSide: BreastSide? { feeds.first { $0.kind == .breast }?.nursing.lastSide }
    private var lastBottle: Feed? { feeds.first { $0.kind == .bottle } }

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

                if feeds.isEmpty {
                    Section {
                        Text("No feeds yet. Use the buttons below to start nursing or log a bottle.")
                            .foregroundStyle(.secondary)
                    }
                }

                ForEach(DayGrouping.group(feeds) { $0.startedAt }, id: \.day) { group in
                    Section {
                        ForEach(group.items) { feed in
                            row(for: feed)
                        }
                    } header: {
                        DayHeader(day: group.day, summary: summary(for: group))
                    }
                }
            }
            .listStyle(.insetGrouped)
            .safeAreaInset(edge: .bottom, spacing: 0) {
                FeedQuickBar(
                    active: active,
                    suggestedSide: BreastSide.suggestedStart(afterLastSide: lastSide),
                    onNurse: { store.startNursing(on: $0, active: active); logCount += 1 },
                    onSwitch: { if let active { store.switchSide(active); logCount += 1 } },
                    onStop: { if let active { store.stopNursing(active); logCount += 1 } },
                    onBottle: { isLoggingBottle = true }
                )
            }
            .navigationTitle("Feeds")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { isAddingFeed = true } label: {
                        Label("Add Past Feed", systemImage: "plus")
                    }
                }
            }
        }
        .sensoryFeedback(.success, trigger: logCount)
        .sheet(item: $editing) { feed in
            FeedEditor(mode: .edit(feed), store: store, unit: unit, now: clock.now())
        }
        .sheet(isPresented: $isAddingFeed) {
            FeedEditor(mode: .add(lastBottleML: lastBottle?.amountML, lastContent: lastBottle?.bottleContent), store: store, unit: unit, now: clock.now())
        }
        .sheet(isPresented: $isLoggingBottle) {
            BottleSheet(
                unit: unit,
                lastAmountML: lastBottle?.amountML,
                lastContent: lastBottle?.bottleContent,
                now: clock.now()
            ) { amountML, content, date in
                store.logBottle(amountML: amountML, content: content, at: date)
                logCount += 1
            }
            .presentationDetents([.medium, .large])
        }
    }

    private func todayPanel(now: Date) -> some View {
        let records = feeds.map { $0.record(at: now) }
        let totals = DailyTotals(feeds: records, diapers: [], on: now)
        let since = FeedHistory.lastFeedStart(records, now: now).map { now.timeIntervalSince($0) }
        return TileGrid(tiles: [
            .init(
                title: "Last feed",
                text: since.map { "\(DurationFormat.short($0)) ago" } ?? "–",
                spoken: since.map { "\(spokenDuration($0)) ago" } ?? "None logged"
            ),
            .init(title: "Feeds", text: "\(totals.feeds)", spoken: "\(totals.feeds)"),
            .init(
                title: "Nursing",
                text: totals.nursingSessions == 0 ? "–" : DurationFormat.short(totals.nursingTime),
                spoken: totals.nursingSessions == 0 ? "None" : spokenDuration(totals.nursingTime)
            ),
            .init(
                title: "Bottle",
                text: totals.bottles == 0 ? "–" : unit.format(ml: totals.bottleML),
                spoken: totals.bottles == 0 ? "None" : unit.format(ml: totals.bottleML)
            ),
        ])
    }

    @ViewBuilder
    private func row(for feed: Feed) -> some View {
        if feed.isActive {
            // Edited through the live controls, not the editor.
            FeedRow(feed: feed, unit: unit)
        } else {
            Button { editing = feed } label: { FeedRow(feed: feed, unit: unit) }
                .tint(Color.primary)
                .swipeActions {
                    Button(role: .destructive) { store.delete(feed) } label: { Label("Delete", systemImage: "trash") }
                }
        }
    }

    private func summary(for group: DayGroup<Feed>) -> String {
        let now = clock.now()
        let totals = DailyTotals(feeds: group.items.map { $0.record(at: now) }, diapers: [], on: group.day)
        var parts = [totals.feeds == 1 ? "1 feed" : "\(totals.feeds) feeds"]
        if totals.nursingSessions > 0 { parts.append(DurationFormat.short(totals.nursingTime)) }
        if totals.bottles > 0 { parts.append(unit.format(ml: totals.bottleML)) }
        return parts.joined(separator: " · ")
    }
}

#Preview("Day of feeds") {
    FeedView()
        .modelContainer(PreviewData.container(scenario: .feeding))
}

#Preview("Nursing now") {
    FeedView()
        .modelContainer(PreviewData.container(scenario: .nursing))
}

#Preview("Empty") {
    FeedView()
        .modelContainer(PreviewData.container(scenario: .empty))
}

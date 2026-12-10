import NestieCore
import SwiftData
import SwiftUI

/// Feeds and diapers: today's totals, a day-grouped history, and a
/// thumb-reach quick-add bar with the live nursing timer.
struct FeedView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.clock) private var clock
    @AppStorage(VolumeUnit.storageKey) private var unit: VolumeUnit = .default(for: .current)

    @Query(sort: \Feed.startedAt, order: .reverse) private var feeds: [Feed]
    @Query(sort: \Diaper.changedAt, order: .reverse) private var diapers: [Diaper]

    @State private var editing: FeedLogEntry?
    @State private var isAddingFeed = false
    @State private var isAddingDiaper = false
    @State private var isLoggingBottle = false
    /// Bumped on every explicit log so the haptic fires on taps only.
    @State private var logCount = 0

    private static let todayRefresh: TimeInterval = 30

    private var store: FeedStore { FeedStore(context: context, clock: clock) }
    private var active: Feed? { feeds.first { $0.isActive && $0.kind == .breast } }
    private var lastSide: BreastSide? { feeds.first { $0.kind == .breast }?.nursing.lastSide }
    private var lastBottle: Feed? { feeds.first { $0.kind == .bottle } }

    private var entries: [FeedLogEntry] {
        feeds.map(FeedLogEntry.feed) + diapers.map(FeedLogEntry.diaper)
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    TimelineView(.periodic(from: .now, by: Self.todayRefresh)) { _ in
                        let now = clock.now()
                        TodayPanel(
                            totals: totals(feeds: feeds, diapers: diapers, on: now, now: now),
                            sinceLastFeed: FeedHistory.lastFeedStart(feeds.map { $0.record(at: now) }, now: now)
                                .map { now.timeIntervalSince($0) },
                            unit: unit
                        )
                    }
                } header: {
                    Text("Today")
                }

                if entries.isEmpty {
                    Section {
                        Text("Nothing logged yet. Use the buttons below to log a feed or diaper.")
                            .foregroundStyle(.secondary)
                    }
                }

                ForEach(DayGrouping.group(entries) { $0.date }, id: \.day) { group in
                    Section {
                        ForEach(group.items) { entry in
                            row(for: entry)
                        }
                    } header: {
                        DayHeader(day: group.day, totals: totals(for: group))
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
                    onBottle: { isLoggingBottle = true },
                    onDiaper: { store.logDiaper($0, at: clock.now()); logCount += 1 }
                )
            }
            .navigationTitle("Feeds & Diapers")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { toolbar }
        }
        .sensoryFeedback(.success, trigger: logCount)
        .sheet(item: $editing) { entry in
            switch entry {
            case .feed(let feed):
                FeedEditor(mode: .edit(feed), store: store, unit: unit, now: clock.now())
            case .diaper(let diaper):
                DiaperEditor(mode: .edit(diaper), store: store, now: clock.now())
            }
        }
        .sheet(isPresented: $isAddingFeed) {
            FeedEditor(mode: .add(lastBottleML: lastBottle?.amountML, lastContent: lastBottle?.bottleContent), store: store, unit: unit, now: clock.now())
        }
        .sheet(isPresented: $isAddingDiaper) {
            DiaperEditor(mode: .add, store: store, now: clock.now())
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

    @ViewBuilder
    private func row(for entry: FeedLogEntry) -> some View {
        switch entry {
        case .feed(let feed) where feed.isActive:
            // Edited through the live controls, not the editor.
            FeedRow(feed: feed, unit: unit)
        case .feed(let feed):
            Button { editing = entry } label: { FeedRow(feed: feed, unit: unit) }
                .tint(Color.primary)
                .swipeActions {
                    Button(role: .destructive) { store.delete(feed) } label: { Label("Delete", systemImage: "trash") }
                }
        case .diaper(let diaper):
            Button { editing = entry } label: { DiaperRow(diaper: diaper) }
                .tint(Color.primary)
                .swipeActions {
                    Button(role: .destructive) { store.delete(diaper) } label: { Label("Delete", systemImage: "trash") }
                }
        }
    }

    @ToolbarContentBuilder private var toolbar: some ToolbarContent {
        ToolbarItem(placement: .topBarTrailing) {
            Menu {
                Button { isAddingFeed = true } label: {
                    Label("Add Past Feed", systemImage: "plus")
                }
                Button { isAddingDiaper = true } label: {
                    Label("Add Past Diaper", systemImage: "plus")
                }
            } label: {
                Label("Add", systemImage: "plus.circle")
            }
        }
    }

    private func totals(feeds: [Feed], diapers: [Diaper], on day: Date, now: Date) -> DailyTotals {
        DailyTotals(feeds: feeds.map { $0.record(at: now) }, diapers: diapers.map(\.record), on: day)
    }

    private func totals(for group: DayGroup<FeedLogEntry>) -> DailyTotals {
        var dayFeeds: [Feed] = []
        var dayDiapers: [Diaper] = []
        for entry in group.items {
            switch entry {
            case .feed(let feed): dayFeeds.append(feed)
            case .diaper(let diaper): dayDiapers.append(diaper)
            }
        }
        return totals(feeds: dayFeeds, diapers: dayDiapers, on: group.day, now: clock.now())
    }
}

/// One row of the merged history.
enum FeedLogEntry: Identifiable {
    case feed(Feed)
    case diaper(Diaper)

    var id: PersistentIdentifier {
        switch self {
        case .feed(let feed): feed.persistentModelID
        case .diaper(let diaper): diaper.persistentModelID
        }
    }

    var date: Date {
        switch self {
        case .feed(let feed): feed.startedAt
        case .diaper(let diaper): diaper.changedAt
        }
    }
}

#Preview("Day of logs") {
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

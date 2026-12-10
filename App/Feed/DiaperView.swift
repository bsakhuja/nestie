import NestieCore
import SwiftData
import SwiftUI

/// Diapers: today's counts, a day-grouped history, and one-tap logging.
struct DiaperView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.clock) private var clock

    @Query(sort: \Diaper.changedAt, order: .reverse) private var diapers: [Diaper]

    @State private var editing: Diaper?
    @State private var isAdding = false
    @State private var logCount = 0

    private static let todayRefresh: TimeInterval = 30

    private var store: FeedStore { FeedStore(context: context, clock: clock) }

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

                if diapers.isEmpty {
                    Section {
                        Text("No diapers yet. Tap Wet, Dirty or Both below after a change.")
                            .foregroundStyle(.secondary)
                    }
                }

                ForEach(DayGrouping.group(diapers) { $0.changedAt }, id: \.day) { group in
                    Section {
                        ForEach(group.items) { diaper in
                            Button { editing = diaper } label: { DiaperRow(diaper: diaper) }
                                .tint(Color.primary)
                                .swipeActions {
                                    Button(role: .destructive) { store.delete(diaper) } label: {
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
                HStack(spacing: 10) {
                    ForEach(DiaperKind.allCases) { kind in
                        Button {
                            store.logDiaper(kind, at: clock.now())
                            logCount += 1
                        } label: {
                            QuickButtonLabel(title: kind == .both ? "Both" : kind.title, systemImage: kind.systemImage)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Log \(kind.title.lowercased()) diaper")
                    }
                }
                .quickBarChrome()
            }
            .navigationTitle("Diapers")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { isAdding = true } label: {
                        Label("Add Past Diaper", systemImage: "plus")
                    }
                }
            }
        }
        .sensoryFeedback(.success, trigger: logCount)
        .sheet(item: $editing) { diaper in
            DiaperEditor(mode: .edit(diaper), store: store, now: clock.now())
        }
        .sheet(isPresented: $isAdding) {
            DiaperEditor(mode: .add, store: store, now: clock.now())
        }
    }

    private func todayPanel(now: Date) -> some View {
        let totals = DailyTotals(feeds: [], diapers: diapers.map(\.record), on: now)
        let since = diapers.lazy.map(\.changedAt).first { $0 <= now }.map { now.timeIntervalSince($0) }
        return TileGrid(tiles: [
            .init(
                title: "Last change",
                text: since.map { "\(DurationFormat.short($0)) ago" } ?? "–",
                spoken: since.map { "\(spokenDuration($0)) ago" } ?? "None logged"
            ),
            .init(title: "Diapers", text: "\(totals.diapers)", spoken: "\(totals.diapers)"),
            .init(title: "Wet", text: "\(totals.wet)", spoken: "\(totals.wet)"),
            .init(title: "Dirty", text: "\(totals.dirty)", spoken: "\(totals.dirty)"),
        ])
    }

    private func summary(for group: DayGroup<Diaper>) -> String {
        let totals = DailyTotals(feeds: [], diapers: group.items.map(\.record), on: group.day)
        return "\(totals.wet) wet · \(totals.dirty) dirty"
    }
}

extension DiaperKind {
    var systemImage: String {
        switch self {
        case .wet: "drop.fill"
        case .dirty: "smallcircle.filled.circle"
        case .both: "drop.circle.fill"
        }
    }
}

#Preview("Two days") {
    DiaperView()
        .modelContainer(PreviewData.container(scenario: .feeding))
}

#Preview("Empty") {
    DiaperView()
        .modelContainer(PreviewData.container(scenario: .empty))
}

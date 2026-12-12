import NestieCore
import SwiftData
import SwiftUI

/// A day's log with quick navigation: chevrons in the toolbar or a
/// horizontal swipe move one day at a time, up to today.
struct DayLogView: View {
    let kinds: Set<HistoryKind>
    @Environment(\.clock) private var clock
    @State private var day: Date

    init(day: Date, kinds: Set<HistoryKind>) {
        self.kinds = kinds
        _day = State(initialValue: Calendar.current.startOfDay(for: day))
    }

    private var calendar: Calendar { .current }
    private var today: Date { calendar.startOfDay(for: clock.now()) }
    private var canGoForward: Bool { day < today }

    private func shift(_ days: Int) {
        guard let target = calendar.date(byAdding: .day, value: days, to: day) else { return }
        let start = calendar.startOfDay(for: target)
        guard start <= today else { return }
        day = start
    }

    var body: some View {
        DayLogContent(day: day, kinds: kinds)
            .id(day)
            .simultaneousGesture(
                DragGesture(minimumDistance: 40).onEnded { drag in
                    guard abs(drag.translation.width) > abs(drag.translation.height) * 2 else { return }
                    shift(drag.translation.width < 0 ? 1 : -1)
                }
            )
            .navigationTitle(day.formatted(.dateTime.weekday(.wide).month(.abbreviated).day()))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItemGroup(placement: .topBarTrailing) {
                    Button { shift(-1) } label: { Label("Previous day", systemImage: "chevron.left") }
                    Button { shift(1) } label: { Label("Next day", systemImage: "chevron.right") }
                        .disabled(!canGoForward)
                }
            }
    }
}

/// One day's log across trackers, oldest first so it reads as the day
/// happened. Rows are the same ones the tabs use (including "Logged by"
/// labels); tapping one opens its editor.
private struct DayLogContent: View {
    let day: Date
    let kinds: Set<HistoryKind>

    @Environment(\.modelContext) private var context
    @Environment(\.clock) private var clock
    @AppStorage(VolumeUnit.storageKey) private var unit: VolumeUnit = .default(for: .current)

    @Query private var feeds: [Feed]
    @Query private var diapers: [Diaper]
    @Query private var sleeps: [Sleep]
    @Query private var contractions: [Contraction]
    @Query private var readings: [BloodPressureReading]

    @State private var editing: DayEntry?

    private let interval: DateInterval

    init(day: Date, kinds: Set<HistoryKind>) {
        self.day = day
        self.kinds = kinds
        let interval = Calendar.current.dateInterval(of: .day, for: day)
            ?? DateInterval(start: Calendar.current.startOfDay(for: day), duration: 24 * 3600)
        self.interval = interval
        let start = interval.start
        let end = interval.end
        let sleepStart = start.addingTimeInterval(-HistoryWindow.sleepLookback)
        let readingStart = start.addingTimeInterval(-HistoryWindow.bloodPressureLookback)
        _feeds = Query(filter: #Predicate<Feed> { $0.startedAt >= start && $0.startedAt < end }, sort: \Feed.startedAt)
        _diapers = Query(filter: #Predicate<Diaper> { $0.changedAt >= start && $0.changedAt < end }, sort: \Diaper.changedAt)
        _sleeps = Query(filter: #Predicate<Sleep> { $0.startedAt >= sleepStart && $0.startedAt < end }, sort: \Sleep.startedAt)
        _contractions = Query(filter: #Predicate<Contraction> { $0.startedAt >= start && $0.startedAt < end }, sort: \Contraction.startedAt)
        _readings = Query(filter: #Predicate<BloodPressureReading> { $0.measuredAt >= readingStart && $0.measuredAt < end }, sort: \BloodPressureReading.measuredAt)
    }

    // MARK: - Data

    /// Sleeps that touch the day, including one that began the night before.
    private func daySleeps(now: Date) -> [Sleep] {
        sleeps.filter { $0.record.overlaps(interval, now: now) }
    }

    private func entries(now: Date) -> [DayEntry] {
        var result: [DayEntry] = []
        if kinds.contains(.feed) { result += feeds.map(DayEntry.feed) }
        if kinds.contains(.diaper) { result += diapers.map(DayEntry.diaper) }
        if kinds.contains(.sleep) { result += daySleeps(now: now).map(DayEntry.sleep) }
        if kinds.contains(.contraction) { result += contractions.map(DayEntry.contraction) }
        if kinds.contains(.bloodPressure) {
            result += readings.filter { interval.contains($0.measuredAt) }.map(DayEntry.reading)
        }
        return result.sorted { $0.time(in: interval) < $1.time(in: interval) }
    }

    private func summary(now: Date) -> DaySummary {
        DaySummary(
            day: day,
            input: HistoryInput(
                feeds: feeds.map { $0.record(at: now) },
                diapers: diapers.map(\.record),
                sleeps: daySleeps(now: now).map(\.record),
                contractions: contractions.map { ContractionSample($0) },
                bloodPressure: readings.map(\.record)
            ),
            now: now
        )
    }

    private func tiles(_ summary: DaySummary) -> [TileGrid.Tile] {
        var tiles: [TileGrid.Tile] = []
        if kinds.contains(.feed) {
            tiles.append(.init(title: "Feeds", text: "\(summary.totals.feeds)", spoken: "\(summary.totals.feeds)"))
        }
        if kinds.contains(.diaper) {
            tiles.append(.init(title: "Diapers", text: "\(summary.totals.diapers)", spoken: "\(summary.totals.diapers)"))
        }
        if kinds.contains(.sleep) {
            let total = summary.sleep.total
            tiles.append(.init(
                title: "Sleep",
                text: total > 0 ? DurationFormat.short(total) : "–",
                spoken: total > 0 ? spokenDuration(total) : "None"
            ))
            tiles.append(.init(title: "Naps", text: "\(summary.sleep.naps)", spoken: "\(summary.sleep.naps)"))
        }
        if kinds.contains(.contraction) {
            tiles.append(.init(title: "Contractions", text: "\(summary.contractions)", spoken: "\(summary.contractions)"))
        }
        if kinds.contains(.bloodPressure) {
            tiles.append(.init(title: "BP readings", text: "\(summary.bloodPressureReadings)", spoken: "\(summary.bloodPressureReadings)"))
        }
        return tiles
    }

    // MARK: - Body

    var body: some View {
        let now = clock.now()
        let list = entries(now: now)
        List {
            Section {
                TileGrid(tiles: tiles(summary(now: now)))
            }
            Section {
                if list.isEmpty {
                    Text("Nothing logged on this day.")
                        .foregroundStyle(.secondary)
                }
                ForEach(list) { entry in
                    Button { editing = entry } label: { row(for: entry) }
                        .tint(Color.primary)
                }
            } header: {
                Text("Log")
            }
        }
        .listStyle(.insetGrouped)
        .sheet(item: $editing) { entry in editor(for: entry) }
    }

    @ViewBuilder
    private func row(for entry: DayEntry) -> some View {
        switch entry {
        case .feed(let feed):
            FeedRow(feed: feed, unit: unit)
        case .diaper(let diaper):
            DiaperRow(diaper: diaper)
        case .sleep(let sleep):
            VStack(alignment: .leading, spacing: 2) {
                SleepRow(sleep: sleep)
                if let note = continuationNote(for: sleep) {
                    Text(note)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .padding(.leading, 36)
                }
            }
        case .contraction(let contraction):
            HistoryContractionRow(contraction: contraction)
        case .reading(let reading):
            BloodPressureRow(
                reading: reading,
                assessment: BPAssessor.assess(reading.record, among: readings.map(\.record))
            )
        }
    }

    /// Sleep that crosses midnight is listed on both days; say so.
    private func continuationNote(for sleep: Sleep) -> String? {
        if sleep.startedAt < interval.start { return "Started the night before" }
        if let end = sleep.endedAt, end > interval.end { return "Continues past midnight" }
        return nil
    }

    @ViewBuilder
    private func editor(for entry: DayEntry) -> some View {
        switch entry {
        case .feed(let feed):
            FeedEditor(mode: .edit(feed), store: FeedStore(context: context, clock: clock), unit: unit, now: clock.now())
        case .diaper(let diaper):
            DiaperEditor(mode: .edit(diaper), store: FeedStore(context: context, clock: clock), now: clock.now())
        case .sleep(let sleep):
            SleepEditor(mode: .edit(sleep), store: SleepStore(context: context, clock: clock), now: clock.now())
        case .contraction(let contraction):
            ContractionEditor(mode: .edit(contraction), store: ContractionStore(context: context, clock: clock), now: clock.now())
        case .reading(let reading):
            BloodPressureEditor(
                mode: .edit(reading),
                store: BloodPressureStore(context: context, clock: clock),
                history: readings.map(\.record),
                now: clock.now()
            )
        }
    }
}

/// One line of a day's log. Also the item an editor sheet is presented for.
enum DayEntry: Identifiable {
    case feed(Feed)
    case diaper(Diaper)
    case sleep(Sleep)
    case contraction(Contraction)
    case reading(BloodPressureReading)

    var id: UUID {
        switch self {
        case .feed(let value): value.id
        case .diaper(let value): value.id
        case .sleep(let value): value.id
        case .contraction(let value): value.id
        case .reading(let value): value.id
        }
    }

    /// Sort key within `interval`; a sleep from the night before sorts first.
    func time(in interval: DateInterval) -> Date {
        switch self {
        case .feed(let value): value.startedAt
        case .diaper(let value): value.changedAt
        case .sleep(let value): max(value.startedAt, interval.start)
        case .contraction(let value): value.startedAt
        case .reading(let value): value.measuredAt
        }
    }
}

private struct HistoryContractionRow: View {
    let contraction: Contraction

    private var detail: String {
        if contraction.isActive { return "In progress" }
        return contraction.duration.map(DurationFormat.clock) ?? "Check times"
    }

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Image(systemName: "timer")
                .foregroundStyle(Color.accentColor)
                .frame(width: 24)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text("Contraction")
                    .font(.body.weight(.medium))
                Text(detail)
                    .font(.subheadline)
                    .foregroundStyle(contraction.isActive ? Color(.activeText) : .secondary)
                    .monospacedDigit()
                if let by = AuthorName.otherParent(contraction.loggedBy) {
                    Text("Logged by \(by)")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            Spacer(minLength: 12)
            Text(contraction.startedAt, format: .dateTime.hour().minute())
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .monospacedDigit()
        }
        .padding(.vertical, 2)
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityText)
        .accessibilityHint("Double-tap to edit.")
    }

    private var accessibilityText: String {
        let time = contraction.startedAt.formatted(date: .omitted, time: .shortened)
        let length = contraction.isActive ? "in progress" : (contraction.duration.map { "lasted \(spokenDuration($0))" } ?? "end time is before start time")
        let by = AuthorName.otherParent(contraction.loggedBy).map { ", logged by \($0)" } ?? ""
        return "Contraction at \(time), \(length)\(by)"
    }
}

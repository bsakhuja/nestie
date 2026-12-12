import NestieCore
import SwiftData
import SwiftUI

/// Calendar history: a month grid with a small marker per tracker per day.
/// Tap a day for that day's log. Which trackers show follows the app mode
/// (after birth: feeds, diapers, sleep; pregnancy: contractions, blood
/// pressure; both: all). The tab itself is hideable like any other.
struct HistoryView: View {
    @Environment(\.clock) private var clock
    @AppStorage(AppMode.storageKey) private var mode: AppMode = .default

    /// Start of the month on screen.
    @State private var month = MonthGrid(containing: Date()).month
    @State private var selectedDay: Date?

    private var kinds: Set<HistoryKind> { HistoryKind.kinds(for: mode) }

    private var currentMonth: Date { MonthGrid(containing: clock.now()).month }

    private func shift(_ months: Int) {
        let target = MonthGrid(containing: month).shifted(byMonths: months).month
        guard target <= currentMonth else { return }
        month = target
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    MonthHeader(
                        month: month,
                        isCurrentMonth: month >= currentMonth,
                        onShift: shift,
                        onToday: { month = currentMonth }
                    )
                    MonthCalendar(
                        grid: MonthGrid(containing: month),
                        kinds: kinds,
                        now: clock.now(),
                        onSelect: { selectedDay = $0 }
                    )
                    .id(month)
                    HistoryLegend(kinds: kinds)
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 24)
            }
            .scrollBounceBehavior(.basedOnSize)
            .background { Color(.systemGroupedBackground).ignoresSafeArea() }
            // Horizontal swipe to change month; vertical drags still scroll.
            .simultaneousGesture(
                DragGesture(minimumDistance: 40).onEnded { drag in
                    guard abs(drag.translation.width) > abs(drag.translation.height) * 2 else { return }
                    shift(drag.translation.width < 0 ? 1 : -1)
                }
            )
            .navigationTitle("History")
            .navigationBarTitleDisplayMode(.inline)
            .navigationDestination(item: $selectedDay) { day in
                DayLogView(day: day, kinds: kinds)
            }
        }
    }
}

// MARK: - Header and legend

private struct MonthHeader: View {
    let month: Date
    let isCurrentMonth: Bool
    let onShift: (Int) -> Void
    let onToday: () -> Void

    var body: some View {
        HStack {
            Button { onShift(-1) } label: {
                Image(systemName: "chevron.left").frame(width: 44, height: 44)
            }
            .accessibilityLabel("Previous month")

            Spacer(minLength: 8)
            VStack(spacing: 2) {
                Text(month, format: .dateTime.month(.wide).year())
                    .font(.headline)
                if !isCurrentMonth {
                    Button("Back to this month", action: onToday)
                        .font(.caption)
                }
            }
            .accessibilityElement(children: .combine)
            Spacer(minLength: 8)

            Button { onShift(1) } label: {
                Image(systemName: "chevron.right").frame(width: 44, height: 44)
            }
            .disabled(isCurrentMonth)
            .accessibilityLabel("Next month")
        }
    }
}

private struct HistoryLegend: View {
    let kinds: Set<HistoryKind>

    private var ordered: [HistoryKind] { HistoryKind.allCases.filter(kinds.contains) }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 120), alignment: .leading)], alignment: .leading, spacing: 6) {
                ForEach(ordered) { kind in
                    Label {
                        Text(kind.title).font(.footnote)
                    } icon: {
                        Image(systemName: kind.symbol).font(.system(size: 9)).foregroundStyle(kind.tint)
                    }
                }
            }
            Text("Darker markers mean a busier day compared with the rest of the month. Sleep that runs past midnight counts toward each day it covers.")
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Month grid

/// One month. Fetches only that month's entries (sleeps with a little
/// lookback for ones that began the night before), so the cost follows what
/// is on screen rather than the whole history.
private struct MonthCalendar: View {
    let grid: MonthGrid
    let kinds: Set<HistoryKind>
    let now: Date
    let onSelect: (Date) -> Void

    @Query private var feeds: [Feed]
    @Query private var diapers: [Diaper]
    @Query private var sleeps: [Sleep]
    @Query private var contractions: [Contraction]
    @Query private var readings: [BloodPressureReading]

    init(grid: MonthGrid, kinds: Set<HistoryKind>, now: Date, onSelect: @escaping (Date) -> Void) {
        self.grid = grid
        self.kinds = kinds
        self.now = now
        self.onSelect = onSelect
        let start = grid.interval.start
        let end = grid.interval.end
        let sleepStart = start.addingTimeInterval(-HistoryWindow.sleepLookback)
        _feeds = Query(filter: #Predicate<Feed> { $0.startedAt >= start && $0.startedAt < end }, sort: \Feed.startedAt)
        _diapers = Query(filter: #Predicate<Diaper> { $0.changedAt >= start && $0.changedAt < end }, sort: \Diaper.changedAt)
        _sleeps = Query(filter: #Predicate<Sleep> { $0.startedAt >= sleepStart && $0.startedAt < end }, sort: \Sleep.startedAt)
        _contractions = Query(filter: #Predicate<Contraction> { $0.startedAt >= start && $0.startedAt < end }, sort: \Contraction.startedAt)
        _readings = Query(filter: #Predicate<BloodPressureReading> { $0.measuredAt >= start && $0.measuredAt < end }, sort: \BloodPressureReading.measuredAt)
    }

    private var monthHistory: MonthHistory {
        MonthHistory(
            grid: grid,
            input: HistoryInput(
                feeds: feeds.map { $0.record(at: now) },
                diapers: diapers.map(\.record),
                sleeps: sleeps.map(\.record),
                contractions: contractions.map { ContractionSample($0) },
                bloodPressure: readings.map(\.record)
            ),
            now: now
        )
    }

    private let columns = Array(repeating: GridItem(.flexible(), spacing: 4), count: 7)

    var body: some View {
        let history = monthHistory
        let cells = Array(grid.weeks.joined().enumerated())
        VStack(spacing: 6) {
            LazyVGrid(columns: columns, spacing: 4) {
                ForEach(Array(grid.weekdayHeaders.enumerated()), id: \.offset) { entry in
                    Text(entry.element)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .accessibilityHidden(true)
                }
            }
            LazyVGrid(columns: columns, spacing: 4) {
                ForEach(cells, id: \.offset) { cell in
                    if let day = cell.element {
                        DayCell(
                            day: day,
                            markers: history.markers(for: day, kinds: kinds),
                            spoken: history.summary(for: day)?.spokenParts(kinds: kinds) ?? [],
                            isToday: Calendar.current.isDate(day, inSameDayAs: now),
                            isFuture: day > now,
                            onSelect: { onSelect(day) }
                        )
                    } else {
                        Color.clear.frame(height: 56)
                    }
                }
            }
        }
    }
}

private struct DayCell: View {
    let day: Date
    let markers: [DayMarker]
    let spoken: [String]
    let isToday: Bool
    let isFuture: Bool
    let onSelect: () -> Void

    private var accessibilityText: String {
        let date = day.formatted(.dateTime.weekday(.wide).month(.wide).day())
        let today = isToday ? "Today, " : ""
        return spoken.isEmpty ? "\(today)\(date), nothing logged" : "\(today)\(date), " + spoken.joined(separator: ", ")
    }

    var body: some View {
        Button(action: onSelect) {
            VStack(spacing: 4) {
                Text(day, format: .dateTime.day())
                    .font(.callout.weight(isToday ? .bold : .regular))
                    .monospacedDigit()
                    .foregroundStyle(isFuture ? .secondary : .primary)
                    .frame(width: 28, height: 28)
                    .background {
                        if isToday { Circle().fill(Color.accentColor.opacity(0.22)) }
                    }
                // Fixed-size glyphs: five of them have to fit a cell at any text size.
                HStack(spacing: 1) {
                    ForEach(markers) { marker in
                        Image(systemName: marker.isAlert ? "exclamationmark.circle.fill" : marker.kind.symbol)
                            .font(.system(size: 8))
                            .foregroundStyle(marker.isAlert ? Color.red : marker.kind.tint)
                            .opacity(marker.level.opacity)
                    }
                }
                .frame(height: 10)
            }
            .frame(maxWidth: .infinity, minHeight: 56)
            .background(RoundedRectangle(cornerRadius: 8).fill(Color(.secondarySystemGroupedBackground)))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityText)
        .accessibilityHint("Opens the log for this day.")
        .accessibilityAddTraits(.isButton)
    }
}

#Preview("After birth: heavy history") {
    HistoryView()
        .defaultAppStorage(.history(.afterBirth))
        .modelContainer(PreviewData.container(scenario: .heavyHistory))
}

#Preview("Pregnancy") {
    HistoryView()
        .defaultAppStorage(.history(.pregnancy))
        .modelContainer(PreviewData.container(scenario: .patternMet))
}

#Preview("Empty") {
    HistoryView()
        .modelContainer(PreviewData.container(scenario: .empty))
}

private extension UserDefaults {
    static func history(_ mode: AppMode) -> UserDefaults {
        let defaults = UserDefaults(suiteName: "preview.history.\(mode.rawValue)") ?? .standard
        defaults.set(mode.rawValue, forKey: AppMode.storageKey)
        return defaults
    }
}

import NestieCore
import SwiftData
import SwiftUI

/// The landing tab: a few cards, chosen by `AppMode`, that answer "what's
/// going on right now" and put the common logging actions one tap away.
///
/// - After birth: running nursing / sleep timers, time since the last
///   feed, diaper and sleep, and quick-log buttons.
/// - Pregnancy: the contraction timer with its 5-1-1 progress, and the
///   latest blood pressure reading when there is one.
/// - Both: all of the above, with a running contraction first.
///
/// Everything here reuses the stores, quick-bar controls and NestieCore
/// logic behind the full tabs; nothing is computed twice. A weight card
/// would be one more entry in `content(now:)`.
struct TodayView: View {
    var rule: FiveOneOneRule = .standard
    /// Switches to a full tab. Cards offer an "Open" link to theirs.
    var open: (AppTab) -> Void = { _ in }

    @Environment(\.modelContext) private var context
    @Environment(\.clock) private var clock
    @AppStorage(AppMode.storageKey) private var mode: AppMode = .default
    @AppStorage(VolumeUnit.storageKey) private var unit: VolumeUnit = .default(for: .current)

    @Query(sort: \Feed.startedAt, order: .reverse) private var feeds: [Feed]
    @Query(sort: \Diaper.changedAt, order: .reverse) private var diapers: [Diaper]
    @Query(sort: \Sleep.startedAt, order: .reverse) private var sleeps: [Sleep]
    @Query(sort: \Contraction.startedAt, order: .reverse) private var contractions: [Contraction]
    @Query(sort: \BloodPressureReading.measuredAt, order: .reverse) private var readings: [BloodPressureReading]

    @State private var isLoggingBottle = false
    /// Bumped on explicit logs so haptics fire on taps only, not on edits.
    @State private var logCount = 0
    @State private var contractionTaps = 0

    /// Same cadence as the Today panels in the tabs; running timers use
    /// system-rendered text and don't depend on it.
    private static let refresh: TimeInterval = 30

    private var feedStore: FeedStore { FeedStore(context: context, clock: clock) }
    private var sleepStore: SleepStore { SleepStore(context: context, clock: clock) }
    private var contractionStore: ContractionStore { ContractionStore(context: context, clock: clock) }

    private var activeFeed: Feed? { feeds.first { $0.isActive && $0.kind == .breast } }
    private var activeSleep: Sleep? { sleeps.first { $0.isActive } }
    private var activeContraction: Contraction? { contractions.first { $0.endedAt == nil } }
    private var lastBottle: Feed? { feeds.first { $0.kind == .bottle } }
    private var lastSide: BreastSide? { feeds.first { $0.kind == .breast }?.nursing.lastSide }
    private var samples: [ContractionSample] { contractions.map { ContractionSample($0) } }

    private func shows(_ feature: Feature) -> Bool { mode.includes(feature) }

    var body: some View {
        ScrollView {
            TimelineView(.periodic(from: .now, by: Self.refresh)) { _ in
                content(now: clock.now())
            }
        }
        .scrollBounceBehavior(.basedOnSize)
        .background { Color(.systemGroupedBackground).ignoresSafeArea() }
        .sensoryFeedback(.success, trigger: logCount)
        .sensoryFeedback(.impact(weight: .heavy, intensity: 1), trigger: contractionTaps)
        // Contractions can start here, so keep the Live Activity in step the
        // same way the Contractions tab does (it is idempotent).
        .onChange(of: samples, initial: true) { _, newValue in
            guard mode.includes(.contractions) else { return }
            ContractionLiveActivity.shared.sync(with: newValue, now: clock.now())
        }
        .sheet(isPresented: $isLoggingBottle) {
            BottleSheet(
                unit: unit,
                lastAmountML: lastBottle?.amountML,
                lastContent: lastBottle?.bottleContent,
                now: clock.now()
            ) { amountML, bottleContent, date in
                feedStore.logBottle(amountML: amountML, content: bottleContent, at: date)
                logCount += 1
            }
            .presentationDetents([.medium, .large])
        }
    }

    // MARK: - Content

    @ViewBuilder
    private func content(now: Date) -> some View {
        VStack(spacing: 16) {
            TodayHeader(
                title: TodayGreeting.phrase(at: now),
                subtitle: now.formatted(.dateTime.weekday(.wide).month(.wide).day())
            )

            // Running timers come first: they are the time-critical part.
            if shows(.feed), let feed = activeFeed {
                NursingControls(
                    timer: feed.nursing,
                    onSwitch: { feedStore.switchSide(feed); logCount += 1 },
                    onStop: { feedStore.stopNursing(feed); logCount += 1 }
                )
            }
            if shows(.sleep), let sleep = activeSleep {
                SleepRunningCard(sleep: sleep) { sleepStore.wake(sleep); logCount += 1 }
            }
            if shows(.contractions), activeContraction != nil {
                contractionCard(now: now)
            }

            if shows(.feed) || shows(.diapers) || shows(.sleep) {
                sinceLastCard(now: now)
                quickLogCard(now: now)
            }

            if shows(.contractions), activeContraction == nil {
                contractionCard(now: now)
            }
            if shows(.bloodPressure) {
                bloodPressureCard
            }
        }
        .padding(.horizontal, 20)
        .padding(.bottom, 24)
    }

    // MARK: - Since last

    private func sinceLastCard(now: Date) -> some View {
        let status = TodayStatus(
            feeds: feeds.map { $0.record(at: now) },
            diapers: diapers.map(\.record),
            sleeps: sleeps.map(\.record),
            now: now
        )
        return TodayCard(title: "Since last") {
            VStack(spacing: 14) {
                if shows(.feed) {
                    sinceRow("waterbottle", "Last feed", status.sinceLastFeed)
                }
                if shows(.diapers) {
                    sinceRow("drop", "Last diaper", status.sinceLastDiaper)
                }
                if shows(.sleep) {
                    sleepRow(status.sleep)
                }
            }
            if status.isEmpty {
                Text("Log a feed, diaper or sleep below and the times show up here.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private func sinceRow(_ systemImage: String, _ label: String, _ since: TimeInterval?) -> some View {
        SinceRow(
            systemImage: systemImage,
            label: label,
            value: since.map { "\(DurationFormat.short($0)) ago" } ?? "Not logged yet",
            spoken: since.map { "\(spokenDuration($0)) ago" } ?? "Not logged yet"
        )
    }

    @ViewBuilder
    private func sleepRow(_ status: SleepStatus) -> some View {
        switch status {
        case .asleep(let length):
            SinceRow(systemImage: "moon.zzz.fill", label: "Asleep for", value: DurationFormat.short(length), spoken: spokenDuration(length))
        case .awake(let length):
            SinceRow(systemImage: "moon.zzz", label: "Awake for", value: DurationFormat.short(length), spoken: spokenDuration(length))
        case .unknown:
            SinceRow(systemImage: "moon.zzz", label: "Sleep", value: "Not logged yet", spoken: "Not logged yet")
        }
    }

    // MARK: - Quick log

    private func quickLogCard(now: Date) -> some View {
        let suggestedSide = BreastSide.suggestedStart(afterLastSide: lastSide)
        let sleepKind = SleepKind.suggested(at: now)
        return TodayCard(title: "Quick log") {
            VStack(alignment: .leading, spacing: 14) {
                // While nursing or asleep, the running card above owns the action.
                if shows(.feed), activeFeed == nil {
                    QuickGroup(title: "Feed") {
                        ForEach(BreastSide.allCases) { side in
                            Button {
                                feedStore.startNursing(on: side, active: nil)
                                logCount += 1
                            } label: {
                                QuickButtonLabel(title: side.breastTitle, systemImage: nil, badge: side == suggestedSide ? "Next" : nil)
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("Start breastfeeding on the \(side.title.lowercased()) breast")
                            .accessibilityHint(side == suggestedSide ? "Suggested, since the other side was used last." : "")
                        }
                        Button { isLoggingBottle = true } label: {
                            QuickButtonLabel(title: "Bottle", systemImage: "waterbottle.fill")
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Log bottle")
                    }
                }
                if shows(.diapers) {
                    QuickGroup(title: "Diaper") {
                        ForEach(DiaperKind.allCases) { kind in
                            Button {
                                feedStore.logDiaper(kind, at: clock.now())
                                logCount += 1
                            } label: {
                                QuickButtonLabel(title: kind == .both ? "Both" : kind.title, systemImage: kind.systemImage)
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("Log \(kind.title.lowercased()) diaper")
                        }
                    }
                }
                if shows(.sleep), activeSleep == nil {
                    QuickGroup(title: "Sleep") {
                        Button {
                            sleepStore.start(sleepKind, active: nil)
                            logCount += 1
                        } label: {
                            QuickButtonLabel(
                                title: "Start \(sleepKind.title.lowercased()) sleep",
                                systemImage: sleepKind == .night ? "moon.stars.fill" : "zzz"
                            )
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Start \(sleepKind.title.lowercased()) sleep")
                        .accessibilityHint("Baby has fallen asleep.")
                    }
                }
            }
        }
    }

    // MARK: - Contractions

    private func contractionCard(now: Date) -> some View {
        let stats = ContractionStats(contractions: contractions, now: now, rule: rule)
        return TodayCard(title: "Contractions", onOpen: { open(.contractions) }) {
            TimerButton(activeStartedAt: activeContraction?.startedAt, action: toggleContraction)
                .frame(height: 150)
            if contractions.isEmpty {
                Text("Averages and 5-1-1 progress appear after your first contraction.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            } else {
                Text("Last 60 minutes")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .textCase(.uppercase)
                SummaryPanel(stats: stats)
                FiveOneOnePanel(status: stats.fiveOneOne, rule: rule)
            }
        }
    }

    private func toggleContraction() {
        switch contractionStore.toggle(active: activeContraction) {
        case .started, .stopped: contractionTaps += 1
        case .ignored: break
        }
    }

    // MARK: - Blood pressure

    /// Only shown once there is a reading; the tab itself is where you add
    /// the first one, so Today stays quiet for people who don't track it.
    @ViewBuilder
    private var bloodPressureCard: some View {
        if let latest = readings.first {
            let result = BPAssessor.assess(latest.record, among: readings.map(\.record))
            TodayCard(title: "Blood pressure", onOpen: { open(.bloodPressure) }) {
                HStack(alignment: .firstTextBaseline) {
                    Text("\(latest.systolic)/\(latest.diastolic)")
                        .font(.title.weight(.semibold))
                        .monospacedDigit()
                    Text("mmHg")
                        .foregroundStyle(.secondary)
                    Spacer(minLength: 8)
                    Text(latest.measuredAt.formatted(.relative(presentation: .named)))
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                Label(result.isConfirmedHigh ? "High, repeated" : result.category.title, systemImage: result.category.symbol)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(result.category.tint)
            }
        }
    }
}

// MARK: - Previews

private extension UserDefaults {
    /// Isolated defaults with `mode` preselected, so each preview shows its own mode.
    static func today(_ mode: AppMode) -> UserDefaults {
        let defaults = UserDefaults(suiteName: "preview.today.\(mode.rawValue)") ?? .standard
        defaults.set(mode.rawValue, forKey: AppMode.storageKey)
        return defaults
    }
}

#Preview("After birth: day of feeds") {
    TodayView()
        .defaultAppStorage(.today(.afterBirth))
        .modelContainer(PreviewData.container(scenario: .feeding))
}

#Preview("After birth: nursing now") {
    TodayView()
        .defaultAppStorage(.today(.afterBirth))
        .modelContainer(PreviewData.container(scenario: .nursing))
}

#Preview("After birth: asleep") {
    TodayView()
        .defaultAppStorage(.today(.afterBirth))
        .modelContainer(PreviewData.container(scenario: .sleeping))
}

#Preview("After birth: empty") {
    TodayView()
        .defaultAppStorage(.today(.afterBirth))
        .modelContainer(PreviewData.container(scenario: .empty))
}

#Preview("Pregnancy: contractions") {
    TodayView()
        .defaultAppStorage(.today(.pregnancy))
        .modelContainer(PreviewData.container(scenario: .inProgress))
}

#Preview("Pregnancy: 5-1-1 met") {
    TodayView()
        .defaultAppStorage(.today(.pregnancy))
        .modelContainer(PreviewData.container(scenario: .patternMet))
}

#Preview("Pregnancy: blood pressure") {
    TodayView()
        .defaultAppStorage(.today(.pregnancy))
        .modelContainer(PreviewData.container(scenario: .bloodPressure))
}

#Preview("Pregnancy: empty") {
    TodayView()
        .defaultAppStorage(.today(.pregnancy))
        .modelContainer(PreviewData.container(scenario: .empty))
}

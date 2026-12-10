import NestieCore
import SwiftData
import SwiftUI

struct ContractionsView: View {
    /// Swap for a provider-specific rule (e.g. 4-1-1) if needed.
    var rule: FiveOneOneRule = .standard

    @Environment(\.modelContext) private var context
    @Environment(\.clock) private var clock

    @Query(sort: \Contraction.startedAt, order: .reverse) private var contractions: [Contraction]

    @State private var feedback = FeedbackEvent()
    @State private var editing: Contraction?
    @State private var isAddingMissed = false
    @State private var isConfirmingClear = false
    @State private var shareRequest: ContractionShareRequest?
    @ScaledMetric(relativeTo: .largeTitle) private var buttonHeight: CGFloat = 168

    /// Gap between the floating button and the bottom of the screen area.
    private static let floatingBottomInset: CGFloat = 12

    private var store: ContractionStore { ContractionStore(context: context, clock: clock) }
    private var active: Contraction? { contractions.first { $0.endedAt == nil } }
    private var samples: [ContractionSample] { contractions.map { ContractionSample($0) } }

    private static let statsRefresh: TimeInterval = 15

    private func currentStats() -> ContractionStats {
        ContractionStats(contractions: contractions, now: clock.now(), rule: rule)
    }

    var body: some View {
        #if DEBUG
        let _ = Self._printChanges()
        let _ = Perf.log("ContractionsView.body (\(contractions.count) contractions)")
        #endif
        NavigationStack {
                List {
                    // Stats also re-render whenever the data changes. The ticks
                    // only move the 60-minute window and 5-1-1 staleness, which
                    // don't need second-level precision; ticking every second
                    // re-laid out the List for nothing.
                    Section {
                        TimelineView(.periodic(from: .now, by: Self.statsRefresh)) { _ in
                            SummaryPanel(stats: currentStats())
                        }
                    } header: {
                        Text("Last 60 minutes")
                    }
                    Section {
                        TimelineView(.periodic(from: .now, by: Self.statsRefresh)) { _ in
                            FiveOneOnePanel(status: currentStats().fiveOneOne, rule: rule)
                        }
                    }

                    Section {
                        if contractions.isEmpty {
                            Text("No contractions yet. Tap Start when one begins.")
                                .foregroundStyle(.secondary)
                        }
                        ForEach(ContractionStats.timeline(contractions), id: \.contraction.persistentModelID) { entry in
                            Button { editing = entry.contraction } label: {
                                ContractionRow(entry: entry)
                            }
                            .tint(Color.primary)
                            .swipeActions {
                                Button(role: .destructive) {
                                    store.delete(entry.contraction)
                                } label: {
                                    Label("Delete", systemImage: "trash")
                                }
                            }
                        }
                    } header: {
                        Text("Recent")
                    }
                }
                .listStyle(.insetGrouped)
                // The standard way to pin a footer: the list insets its content
                // by the footer's height, so the last row stops just above it and
                // short lists still keep the button at the bottom.
                .safeAreaInset(edge: .bottom, spacing: 0) {
                    floatingButton
                }
            .navigationTitle("Contractions")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { toolbar }
        }
        .modifier(OptionalKeepAwake(enabled: !Perf.flag("NoKeepAwake")))
        .sensoryFeedback(trigger: feedback) { _, event in event.feedback }
        .accessibilityAction(.magicTap) { toggle() }
        .onChange(of: samples, initial: true) { _, newValue in
            Perf.measure("LiveActivity.sync (\(newValue.count) samples)") {
                ContractionLiveActivity.shared.sync(with: newValue, now: clock.now())
            }
        }
        .sheet(item: $editing) { contraction in
            ContractionEditor(mode: .edit(contraction), store: store, now: clock.now())
        }
        .sheet(isPresented: $isAddingMissed) {
            ContractionEditor(mode: .add, store: store, now: clock.now())
        }
        .sheet(item: $shareRequest) { request in
            ActivityView(items: Perf.measure("share items (\(request.format))") { request.activityItems() })
                .presentationDetents([.medium, .large])
                .ignoresSafeArea()
        }
        .confirmationDialog(
            "Clear this session?",
            isPresented: $isConfirmingClear,
            titleVisibility: .visible
        ) {
            Button("Clear All Contractions", role: .destructive) {
                store.clearSession()
                ContractionLiveActivity.shared.end()
            }
        } message: {
            Text("This deletes all \(contractions.count) contractions. Export first if you want to keep them.")
        }
    }

    private var timerButton: some View {
        TimerButton(activeStartedAt: active?.startedAt, action: toggle)
    }

    /// Bottom inset footer: the button with padding on all sides, over a
    /// soft fade so rows scrolling underneath don't run into its edge.
    private var floatingButton: some View {
        timerButton
            .frame(height: buttonHeight)
            .shadow(color: .black.opacity(Perf.flag("NoShadow") ? 0 : 0.28), radius: Perf.flag("NoShadow") ? 0 : 12, y: 5)
            .padding(.horizontal, 20)
            .padding(.top, 20)
            .padding(.bottom, Self.floatingBottomInset)
            .background {
                LinearGradient(
                    colors: [Color(.systemGroupedBackground).opacity(0), Color(.systemGroupedBackground).opacity(0.92)],
                    startPoint: .top,
                    endPoint: .bottom
                )
                .allowsHitTesting(false)
            }
    }

    @ToolbarContentBuilder private var toolbar: some ToolbarContent {
        ToolbarItem(placement: .topBarTrailing) {
            Menu {
                let _ = Perf.log("toolbar Menu content built (\(contractions.count) contractions)")
                if Perf.flag("SimpleMenu") {
                    Button("Test") {}
                } else {
                Button {
                    shareRequest = ContractionShareRequest(format: .text, samples: samples, rule: rule)
                } label: {
                    Label("Share as Text", systemImage: "doc.plaintext")
                }
                Button {
                    shareRequest = ContractionShareRequest(format: .csv, samples: samples, rule: rule)
                } label: {
                    Label("Share as CSV", systemImage: "tablecells")
                }
                Divider()
                Button {
                    isAddingMissed = true
                } label: {
                    Label("Add Missed Contraction", systemImage: "plus")
                }
                Divider()
                Button(role: .destructive) {
                    isConfirmingClear = true
                } label: {
                    Label("Clear Session", systemImage: "trash")
                }
                .disabled(contractions.isEmpty)
                }
            } label: {
                Label("More", systemImage: "ellipsis.circle")
            }
        }
    }

    private func toggle() {
        switch store.toggle(active: active) {
        case .started: feedback.fire(.started)
        case .stopped: feedback.fire(.stopped)
        case .ignored: break
        }
    }
}

/// Distinct haptics for start and stop, triggered by explicit taps only (not
/// by state changes from edits or sync).
#if DEBUG
private struct OptionalKeepAwake: ViewModifier {
    let enabled: Bool
    @ViewBuilder func body(content: Content) -> some View {
        if enabled { content.keepsScreenAwake() } else { content }
    }
}
#else
private struct OptionalKeepAwake: ViewModifier {
    let enabled: Bool
    func body(content: Content) -> some View { content.keepsScreenAwake() }
}
#endif

private struct FeedbackEvent: Equatable {
    enum Kind { case started, stopped }
    private(set) var kind: Kind = .started
    private(set) var count = 0

    mutating func fire(_ kind: Kind) {
        self.kind = kind
        count += 1
    }

    var feedback: SensoryFeedback? {
        guard count > 0 else { return nil }
        return switch kind {
        case .started: .impact(weight: .heavy, intensity: 1)
        case .stopped: .impact(weight: .light, intensity: 1)
        }
    }
}

#Preview("Session in progress") {
    ContractionsView()
        .modelContainer(PreviewData.container())
}

#Preview("5-1-1 met") {
    ContractionsView()
        .modelContainer(PreviewData.container(scenario: .patternMet))
}

#Preview("Empty") {
    ContractionsView()
        .modelContainer(PreviewData.container(scenario: .empty))
}

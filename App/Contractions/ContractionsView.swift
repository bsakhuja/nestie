import NestieCore
import SwiftData
import SwiftUI

struct ContractionsView: View {
    /// Swap for a provider-specific rule (e.g. 4-1-1) if needed.
    var rule: FiveOneOneRule = .standard

    @Environment(\.modelContext) private var context
    @Environment(\.clock) private var clock

    @Query(sort: \Contraction.startedAt, order: .reverse) private var contractions: [Contraction]

    @State private var lastTapAt: Date?
    @State private var feedback = FeedbackEvent()
    @State private var editing: Contraction?
    @State private var isAddingMissed = false
    @State private var isConfirmingClear = false

    private var store: ContractionStore { ContractionStore(context: context, clock: clock) }
    private var active: Contraction? { contractions.first { $0.endedAt == nil } }
    private var samples: [ContractionSample] { contractions.map { ContractionSample($0) } }

    private func currentStats() -> ContractionStats {
        ContractionStats(contractions: contractions, now: clock.now(), rule: rule)
    }

    var body: some View {
        NavigationStack {
            List {
                // Stats depend on "now" (the window slides), so they tick.
                // Recomputing over a session's worth of rows is trivial.
                Section {
                    TimelineView(.periodic(from: .now, by: 1)) { _ in
                        SummaryPanel(stats: currentStats())
                    }
                } header: {
                    Text("Last 60 minutes")
                }
                Section {
                    TimelineView(.periodic(from: .now, by: 1)) { _ in
                        FiveOneOnePanel(status: currentStats().fiveOneOne, rule: rule)
                    }
                }

                Section("Recent") {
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
                }
            }
            .listStyle(.insetGrouped)
            .safeAreaInset(edge: .bottom, spacing: 0) {
                timerButton
            }
            .navigationTitle("Contractions")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { toolbar }
        }
        .keepsScreenAwake()
        .sensoryFeedback(trigger: feedback) { _, event in event.feedback }
        .accessibilityAction(.magicTap) { toggle() }
        .onChange(of: samples, initial: true) { _, newValue in
            ContractionLiveActivity.shared.sync(with: newValue, now: clock.now())
        }
        .sheet(item: $editing) { contraction in
            ContractionEditor(mode: .edit(contraction), store: store, now: clock.now())
        }
        .sheet(isPresented: $isAddingMissed) {
            ContractionEditor(mode: .add, store: store, now: clock.now())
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
        TimelineView(.periodic(from: .now, by: 1)) { _ in
            TimerButton(activeStartedAt: active?.startedAt, now: clock.now(), action: toggle)
        }
        .containerRelativeFrame(.vertical) { height, _ in height * 0.38 }
        .padding(.horizontal)
        .padding(.bottom, 8)
        .background(.bar)
    }

    @ToolbarContentBuilder private var toolbar: some ToolbarContent {
        ToolbarItem(placement: .topBarTrailing) {
            Menu {
                ShareLink(
                    item: ContractionExport.plainText(contractions, stats: currentStats(), rule: rule),
                    subject: Text("Contractions"),
                    preview: SharePreview("Contractions (text)")
                ) {
                    Label("Share as Text", systemImage: "doc.plaintext")
                }
                ShareLink(
                    item: ContractionCSV(text: ContractionExport.csv(contractions)),
                    preview: SharePreview("Contractions (CSV)")
                ) {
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
            } label: {
                Label("More", systemImage: "ellipsis.circle")
            }
        }
    }

    private func toggle() {
        switch store.toggle(active: active, lastTapAt: &lastTapAt) {
        case .started: feedback.fire(.started)
        case .stopped: feedback.fire(.stopped)
        case .ignored: break
        }
    }
}

/// Distinct haptics for start and stop, triggered by explicit taps only (not
/// by state changes from edits or sync).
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

import NestieCore
import SwiftUI

/// Add a past sleep, or edit / delete one. A running sleep can change its
/// type and start (for "fell asleep 20 minutes ago"), not its end.
struct SleepEditor: View {
    enum Mode {
        case add
        case edit(Sleep)
    }

    let mode: Mode
    let store: SleepStore

    @Environment(\.dismiss) private var dismiss
    @Environment(\.clock) private var clock

    @State private var kind: SleepKind
    @State private var startedAt: Date
    @State private var endedAt: Date
    @State private var isRunning: Bool
    @State private var confirmDelete = false

    init(mode: Mode, store: SleepStore, now: Date) {
        self.mode = mode
        self.store = store
        switch mode {
        case .add:
            let start = now.addingTimeInterval(-90 * 60)
            _kind = State(initialValue: SleepKind.suggested(at: start))
            _startedAt = State(initialValue: start)
            _endedAt = State(initialValue: now)
            _isRunning = State(initialValue: false)
        case .edit(let sleep):
            _kind = State(initialValue: sleep.kind)
            _startedAt = State(initialValue: sleep.startedAt)
            _endedAt = State(initialValue: sleep.endedAt ?? now)
            _isRunning = State(initialValue: sleep.isActive)
        }
    }

    private var isAdding: Bool {
        if case .add = mode { true } else { false }
    }

    private var validationMessage: String? {
        let now = clock.now()
        if startedAt > now { return "Start can't be in the future." }
        if !isRunning {
            if endedAt > now { return "End can't be in the future." }
            if endedAt <= startedAt { return "End must be after the start." }
        }
        return nil
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Picker("Type", selection: $kind) {
                        ForEach(SleepKind.allCases) { Text($0.title).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    DatePicker("Fell asleep", selection: preservingSeconds($startedAt, clock: clock), displayedComponents: [.date, .hourAndMinute])
                    if isRunning {
                        LabeledContent("Woke up", value: "Still asleep")
                    } else {
                        DatePicker("Woke up", selection: preservingSeconds($endedAt, clock: clock), displayedComponents: [.date, .hourAndMinute])
                        LabeledContent("Length", value: DurationFormat.short(max(0, endedAt.timeIntervalSince(startedAt))))
                    }
                } footer: {
                    if let validationMessage {
                        Text(validationMessage).foregroundStyle(.red)
                    }
                }

                if case .edit = mode {
                    Section {
                        Button("Delete Sleep", role: .destructive) { confirmDelete = true }
                    }
                }
            }
            .navigationTitle(isAdding ? "Add Sleep" : "Edit Sleep")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save", action: save)
                        .disabled(validationMessage != nil)
                }
            }
            .confirmationDialog("Delete this sleep?", isPresented: $confirmDelete, titleVisibility: .visible) {
                Button("Delete", role: .destructive) {
                    if case .edit(let sleep) = mode { store.delete(sleep) }
                    dismiss()
                }
            }
        }
    }

    private func save() {
        switch mode {
        case .add: store.log(kind, startedAt: startedAt, endedAt: endedAt)
        case .edit(let sleep): store.update(sleep, kind: kind, startedAt: startedAt, endedAt: isRunning ? nil : endedAt)
        }
        dismiss()
    }
}

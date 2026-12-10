import NestieCore
import SwiftUI

/// Edit or delete a contraction, or add one that was missed.
struct ContractionEditor: View {
    enum Mode {
        case add
        case edit(Contraction)
    }

    let mode: Mode
    let store: ContractionStore

    @Environment(\.dismiss) private var dismiss
    @Environment(\.clock) private var clock

    @State private var startedAt: Date
    @State private var hasEnded: Bool
    @State private var endedAt: Date
    @State private var confirmDelete = false

    init(mode: Mode, store: ContractionStore, now: Date) {
        self.mode = mode
        self.store = store
        switch mode {
        case .add:
            _startedAt = State(initialValue: now.addingTimeInterval(-60))
            _hasEnded = State(initialValue: true)
            _endedAt = State(initialValue: now)
        case .edit(let contraction):
            _startedAt = State(initialValue: contraction.startedAt)
            _hasEnded = State(initialValue: contraction.endedAt != nil)
            _endedAt = State(initialValue: contraction.endedAt ?? now)
        }
    }

    private var validationMessage: String? {
        let now = clock.now()
        if startedAt > now { return "Start can't be in the future." }
        if hasEnded && endedAt < startedAt { return "End must be after start." }
        if hasEnded && endedAt > now { return "End can't be in the future." }
        return nil
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    DatePicker("Started", selection: preservingSeconds($startedAt), displayedComponents: [.date, .hourAndMinute])
                    Toggle("Ended", isOn: $hasEnded)
                    if hasEnded {
                        DatePicker("Ended at", selection: preservingSeconds($endedAt), displayedComponents: [.date, .hourAndMinute])
                    }
                } footer: {
                    if let validationMessage {
                        Text(validationMessage).foregroundStyle(.red)
                    } else if hasEnded {
                        Text("Lasted \(Duration.seconds(max(0, endedAt.timeIntervalSince(startedAt)).rounded()), format: .units(allowed: [.hours, .minutes, .seconds], width: .wide))")
                    }
                }

                if case .edit = mode {
                    Section {
                        Button("Delete Contraction", role: .destructive) { confirmDelete = true }
                    }
                }
            }
            .navigationTitle(isAdding ? "Add Contraction" : "Edit Contraction")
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
            .confirmationDialog("Delete this contraction?", isPresented: $confirmDelete, titleVisibility: .visible) {
                Button("Delete", role: .destructive) {
                    if case .edit(let contraction) = mode { store.delete(contraction) }
                    dismiss()
                }
            }
        }
    }

    /// DatePicker is minute-precision and zeroes seconds when the user spins
    /// it. Route its writes through the merge so edits keep the stored
    /// seconds and only change what the user actually picked.
    private func preservingSeconds(_ value: Binding<Date>) -> Binding<Date> {
        Binding(
            get: { value.wrappedValue },
            set: { picked in
                value.wrappedValue = MinutePickerMerge.merge(picked, keepingSecondsOf: value.wrappedValue, notAfter: clock.now())
            }
        )
    }

    private var isAdding: Bool {
        if case .add = mode { true } else { false }
    }

    private func save() {
        let end = hasEnded ? endedAt : nil
        switch mode {
        case .add:
            store.addManual(startedAt: startedAt, endedAt: end)
        case .edit(let contraction):
            store.update(contraction, startedAt: startedAt, endedAt: end)
        }
        dismiss()
    }
}

import NestieCore
import SwiftUI

/// Add or edit a reading. Arm, position, pulse and note are optional.
struct BloodPressureEditor: View {
    enum Mode {
        case add
        case edit(BloodPressureReading)
    }

    let mode: Mode
    let store: BloodPressureStore
    /// Earlier readings, for "second high reading" context in the preview.
    let history: [BPRecord]

    @Environment(\.dismiss) private var dismiss
    @Environment(\.clock) private var clock

    @State private var systolicText: String
    @State private var diastolicText: String
    @State private var pulseText: String
    @State private var measuredAt: Date
    @State private var arm: BPArm?
    @State private var position: BPPosition?
    @State private var note: String
    @State private var confirmDelete = false

    init(mode: Mode, store: BloodPressureStore, history: [BPRecord], now: Date) {
        self.mode = mode
        self.store = store
        self.history = history
        switch mode {
        case .add:
            _systolicText = State(initialValue: "")
            _diastolicText = State(initialValue: "")
            _pulseText = State(initialValue: "")
            _measuredAt = State(initialValue: now)
            _arm = State(initialValue: nil)
            _position = State(initialValue: .sitting)
            _note = State(initialValue: "")
        case .edit(let reading):
            _systolicText = State(initialValue: String(reading.systolic))
            _diastolicText = State(initialValue: String(reading.diastolic))
            _pulseText = State(initialValue: reading.pulse.map(String.init) ?? "")
            _measuredAt = State(initialValue: reading.measuredAt)
            _arm = State(initialValue: reading.arm)
            _position = State(initialValue: reading.position)
            _note = State(initialValue: reading.note ?? "")
        }
    }

    private var isAdding: Bool {
        if case .add = mode { true } else { false }
    }

    private var systolic: Int? { Int(systolicText.trimmingCharacters(in: .whitespaces)) }
    private var diastolic: Int? { Int(diastolicText.trimmingCharacters(in: .whitespaces)) }
    private var pulse: Int? { Int(pulseText.trimmingCharacters(in: .whitespaces)) }

    /// nil means the form is ready to save.
    private var validationMessage: String? {
        guard let systolic, let diastolic else { return nil }
        if pulseText.trimmingCharacters(in: .whitespaces).isEmpty == false, pulse == nil {
            return "Pulse should be a number."
        }
        if measuredAt > clock.now() { return "The time can't be in the future." }
        return BPValidation.message(systolic: systolic, diastolic: diastolic, pulse: pulse)
    }

    private var canSave: Bool { systolic != nil && diastolic != nil && validationMessage == nil }

    /// Other readings, so an edit isn't compared with itself.
    private var otherHistory: [BPRecord] {
        guard case .edit(let reading) = mode else { return history }
        return history.filter { $0 != reading.record }
    }

    private var preview: BPAssessment? {
        guard canSave, let systolic, let diastolic else { return nil }
        return BPAssessor.assess(BPRecord(systolic: systolic, diastolic: diastolic, pulse: pulse, measuredAt: measuredAt), among: otherHistory)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    LabeledContent("Systolic (top)") {
                        TextField("120", text: $systolicText).keyboardType(.numberPad).multilineTextAlignment(.trailing)
                    }
                    LabeledContent("Diastolic (bottom)") {
                        TextField("80", text: $diastolicText).keyboardType(.numberPad).multilineTextAlignment(.trailing)
                    }
                    LabeledContent("Pulse (optional)") {
                        TextField("bpm", text: $pulseText).keyboardType(.numberPad).multilineTextAlignment(.trailing)
                    }
                } header: {
                    Text("Reading (mmHg)")
                } footer: {
                    if let validationMessage {
                        Text(validationMessage).foregroundStyle(.red)
                    }
                }

                if let preview {
                    Section {
                        Label(preview.isConfirmedHigh ? "High, repeated" : preview.category.title, systemImage: preview.category.symbol)
                            .foregroundStyle(preview.category.tint)
                        Text(preview.summary)
                    } footer: {
                        Text(Disclaimers.bloodPressure)
                    }
                }

                Section("When and how") {
                    DatePicker("Time", selection: $measuredAt, in: ...clock.now(), displayedComponents: [.date, .hourAndMinute])
                    Picker("Position", selection: $position) {
                        Text("Not set").tag(BPPosition?.none)
                        ForEach(BPPosition.allCases) { Text($0.title).tag(Optional($0)) }
                    }
                    Picker("Arm", selection: $arm) {
                        Text("Not set").tag(BPArm?.none)
                        ForEach(BPArm.allCases) { Text($0.title).tag(Optional($0)) }
                    }
                    TextField("Note", text: $note, axis: .vertical)
                }

                if case .edit = mode {
                    Section {
                        Button("Delete Reading", role: .destructive) { confirmDelete = true }
                    }
                }
            }
            .navigationTitle(isAdding ? "Add Reading" : "Edit Reading")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save", action: save).disabled(!canSave)
                }
            }
            .confirmationDialog("Delete this reading?", isPresented: $confirmDelete, titleVisibility: .visible) {
                Button("Delete", role: .destructive) {
                    if case .edit(let reading) = mode { store.delete(reading) }
                    dismiss()
                }
            }
        }
    }

    private func save() {
        guard let systolic, let diastolic else { return }
        let trimmedNote = note.trimmingCharacters(in: .whitespacesAndNewlines)
        let savedNote = trimmedNote.isEmpty ? nil : trimmedNote
        switch mode {
        case .add:
            store.add(systolic: systolic, diastolic: diastolic, pulse: pulse, measuredAt: measuredAt, arm: arm, position: position, note: savedNote)
        case .edit(let reading):
            store.update(reading, systolic: systolic, diastolic: diastolic, pulse: pulse, measuredAt: measuredAt, arm: arm, position: position, note: savedNote)
        }
        dismiss()
    }
}

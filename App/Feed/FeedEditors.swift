import NestieCore
import SwiftUI

/// Log a bottle: amount, contents, time. Defaults to the last bottle's
/// amount and contents, since they rarely change feed to feed.
struct BottleSheet: View {
    let unit: VolumeUnit
    let onSave: (_ amountML: Double, _ content: BottleContent, _ date: Date) -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.clock) private var clock

    @State private var amount: Double
    @State private var content: BottleContent
    @State private var date: Date

    init(
        unit: VolumeUnit,
        lastAmountML: Double?,
        lastContent: BottleContent?,
        now: Date,
        onSave: @escaping (_ amountML: Double, _ content: BottleContent, _ date: Date) -> Void
    ) {
        self.unit = unit
        self.onSave = onSave
        _amount = State(initialValue: lastAmountML.map { unit.snapped(unit.fromML($0)) } ?? unit.defaultAmount)
        _content = State(initialValue: lastContent ?? .breastMilk)
        _date = State(initialValue: now)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    AmountStepper(amount: $amount, unit: unit)
                    Picker("Contents", selection: $content) {
                        ForEach(BottleContent.allCases) { Text($0.title).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    DatePicker("Time", selection: preservingSeconds($date, clock: clock), in: ...clock.now(), displayedComponents: [.date, .hourAndMinute])
                }
            }
            .navigationTitle("Log Bottle")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        onSave(unit.toML(amount), content, date)
                        dismiss()
                    }
                    .disabled(amount <= 0)
                }
            }
        }
    }
}

/// Add a missed feed, or edit / delete a finished one.
struct FeedEditor: View {
    enum Mode {
        case add(lastBottleML: Double?, lastContent: BottleContent?)
        case edit(Feed)
    }

    let mode: Mode
    let store: FeedStore
    let unit: VolumeUnit

    @Environment(\.dismiss) private var dismiss
    @Environment(\.clock) private var clock

    @State private var kind: FeedKind
    @State private var startedAt: Date
    @State private var left: TimeInterval
    @State private var right: TimeInterval
    @State private var finishedOn: BreastSide
    @State private var amount: Double
    @State private var content: BottleContent
    @State private var confirmDelete = false

    private static let maxSide: TimeInterval = 3 * 60 * 60

    init(mode: Mode, store: FeedStore, unit: VolumeUnit, now: Date) {
        self.mode = mode
        self.store = store
        self.unit = unit
        switch mode {
        case .add(let lastBottleML, let lastContent):
            _kind = State(initialValue: .breast)
            _startedAt = State(initialValue: now.addingTimeInterval(-30 * 60))
            _left = State(initialValue: 10 * 60)
            _right = State(initialValue: 10 * 60)
            _finishedOn = State(initialValue: .right)
            _amount = State(initialValue: lastBottleML.map { unit.snapped(unit.fromML($0)) } ?? unit.defaultAmount)
            _content = State(initialValue: lastContent ?? .breastMilk)
        case .edit(let feed):
            let timer = feed.nursing
            _kind = State(initialValue: feed.kind)
            _startedAt = State(initialValue: feed.startedAt)
            _left = State(initialValue: timer.left)
            _right = State(initialValue: timer.right)
            _finishedOn = State(initialValue: timer.lastSide ?? .right)
            _amount = State(initialValue: feed.amountML.map { unit.snapped(unit.fromML($0)) } ?? unit.defaultAmount)
            _content = State(initialValue: feed.bottleContent ?? .breastMilk)
        }
    }

    private var isAdding: Bool {
        if case .add = mode { true } else { false }
    }

    private var validationMessage: String? {
        if startedAt > clock.now() { return "Start can't be in the future." }
        switch kind {
        case .breast where left + right <= 0: return "Add time on at least one side."
        case .bottle where amount <= 0: return "Enter an amount."
        default: return nil
        }
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Picker("Type", selection: $kind) {
                        ForEach(FeedKind.allCases) { Text($0.title).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    DatePicker("Started", selection: preservingSeconds($startedAt, clock: clock), displayedComponents: [.date, .hourAndMinute])
                }

                Section {
                    switch kind {
                    case .breast:
                        sideStepper(.left, value: $left)
                        sideStepper(.right, value: $right)
                        if isAdding && left > 0 && right > 0 {
                            Picker("Finished on", selection: $finishedOn) {
                                ForEach(BreastSide.allCases) { Text($0.title).tag($0) }
                            }
                        }
                    case .bottle:
                        AmountStepper(amount: $amount, unit: unit)
                        Picker("Contents", selection: $content) {
                            ForEach(BottleContent.allCases) { Text($0.title).tag($0) }
                        }
                        .pickerStyle(.segmented)
                    }
                } footer: {
                    if let validationMessage {
                        Text(validationMessage).foregroundStyle(.red)
                    }
                }

                if case .edit = mode {
                    Section {
                        Button("Delete Feed", role: .destructive) { confirmDelete = true }
                    }
                }
            }
            .navigationTitle(isAdding ? "Add Feed" : "Edit Feed")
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
            .confirmationDialog("Delete this feed?", isPresented: $confirmDelete, titleVisibility: .visible) {
                Button("Delete", role: .destructive) {
                    if case .edit(let feed) = mode { store.delete(feed) }
                    dismiss()
                }
            }
        }
    }

    /// Steps whole minutes but keeps any timer seconds, so an untouched
    /// side saves exactly what the timer recorded.
    private func sideStepper(_ side: BreastSide, value: Binding<TimeInterval>) -> some View {
        Stepper(value: value, in: 0...Self.maxSide, step: 60) {
            LabeledContent(side.title, value: "\(Int(value.wrappedValue / 60)) min")
        }
        .accessibilityValue(spokenDuration(value.wrappedValue))
    }

    private func save() {
        switch mode {
        case .add:
            switch kind {
            case .breast:
                let last: BreastSide = left > 0 && right > 0 ? finishedOn : (right > 0 ? .right : .left)
                store.logBreastfeed(startedAt: startedAt, left: left, right: right, lastSide: last)
            case .bottle:
                store.logBottle(amountML: unit.toML(amount), content: content, at: startedAt)
            }
        case .edit(let feed):
            store.update(feed, kind: kind, startedAt: startedAt, left: left, right: right, amountML: unit.toML(amount), content: content)
        }
        dismiss()
    }
}

/// Add a missed diaper, or edit / delete one.
struct DiaperEditor: View {
    enum Mode {
        case add
        case edit(Diaper)
    }

    let mode: Mode
    let store: FeedStore

    @Environment(\.dismiss) private var dismiss
    @Environment(\.clock) private var clock

    @State private var kind: DiaperKind
    @State private var changedAt: Date
    @State private var confirmDelete = false

    init(mode: Mode, store: FeedStore, now: Date) {
        self.mode = mode
        self.store = store
        switch mode {
        case .add:
            _kind = State(initialValue: .wet)
            _changedAt = State(initialValue: now)
        case .edit(let diaper):
            _kind = State(initialValue: diaper.kind)
            _changedAt = State(initialValue: diaper.changedAt)
        }
    }

    private var isAdding: Bool {
        if case .add = mode { true } else { false }
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Picker("Kind", selection: $kind) {
                        ForEach(DiaperKind.allCases) { Text($0.title).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    DatePicker("Time", selection: preservingSeconds($changedAt, clock: clock), in: ...clock.now(), displayedComponents: [.date, .hourAndMinute])
                }
                if case .edit = mode {
                    Section {
                        Button("Delete Diaper", role: .destructive) { confirmDelete = true }
                    }
                }
            }
            .navigationTitle(isAdding ? "Add Diaper" : "Edit Diaper")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save", action: save)
                }
            }
            .confirmationDialog("Delete this diaper?", isPresented: $confirmDelete, titleVisibility: .visible) {
                Button("Delete", role: .destructive) {
                    if case .edit(let diaper) = mode { store.delete(diaper) }
                    dismiss()
                }
            }
        }
    }

    private func save() {
        switch mode {
        case .add: store.logDiaper(kind, at: changedAt)
        case .edit(let diaper): store.update(diaper, kind: kind, changedAt: changedAt)
        }
        dismiss()
    }
}

/// Bottle amount in the display unit, stepped by the unit's increment.
struct AmountStepper: View {
    @Binding var amount: Double
    let unit: VolumeUnit

    var body: some View {
        Stepper(value: $amount, in: unit.range, step: unit.step) {
            LabeledContent("Amount", value: "\(unit.formatNumber(amount)) \(unit.symbol)")
        }
    }
}

/// DatePicker is minute-precision and zeroes seconds when spun. Route its
/// writes through the merge so edits keep stored seconds (same as the
/// contraction editor).
@MainActor
func preservingSeconds(_ value: Binding<Date>, clock: AppClock) -> Binding<Date> {
    Binding(
        get: { value.wrappedValue },
        set: { picked in
            value.wrappedValue = MinutePickerMerge.merge(picked, keepingSecondsOf: value.wrappedValue, notAfter: clock.now())
        }
    )
}

import NestieCore
import SwiftUI

extension BPCategory {
    var tint: Color {
        switch self {
        case .low: .blue
        case .normal: .green
        case .elevated: .orange
        case .high, .severe: .red
        }
    }

    /// Never rely on color alone: every category also has a symbol and a word.
    var symbol: String {
        switch self {
        case .low: "arrow.down.circle.fill"
        case .normal: "checkmark.circle.fill"
        case .elevated: "arrow.up.circle.fill"
        case .high: "exclamationmark.circle.fill"
        case .severe: "exclamationmark.triangle.fill"
        }
    }
}

struct BloodPressureRow: View {
    let reading: BloodPressureReading
    let assessment: BPAssessment

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Image(systemName: assessment.category.symbol)
                .foregroundStyle(assessment.category.tint)
                .frame(width: 24)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text("\(reading.systolic)/\(reading.diastolic) mmHg")
                    .font(.body.weight(.medium))
                    .monospacedDigit()
                Text(statusText)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 8)
            VStack(alignment: .trailing, spacing: 2) {
                Text(reading.measuredAt.formatted(date: .omitted, time: .shortened))
                if let pulse = reading.pulse {
                    Text("\(pulse) bpm").monospacedDigit()
                }
            }
            .font(.subheadline)
            .foregroundStyle(.secondary)
        }
        .padding(.vertical, 2)
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityText)
        .accessibilityHint("Double-tap to edit.")
    }

    private var statusText: String {
        var parts = [assessment.isConfirmedHigh ? "High, repeated" : assessment.category.title]
        if let position = reading.position { parts.append(position.title) }
        if let arm = reading.arm { parts.append(arm.title) }
        return parts.joined(separator: " · ")
    }

    private var accessibilityText: String {
        var text = "\(reading.systolic) over \(reading.diastolic), \(statusText), "
        text += reading.measuredAt.formatted(date: .omitted, time: .shortened)
        if let pulse = reading.pulse { text += ", pulse \(pulse)" }
        return text
    }
}

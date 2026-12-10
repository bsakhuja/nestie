import Foundation

/// Thresholds for blood pressure guidance, in mmHg. Kept as named constants
/// so they are easy to audit and change in one place.
///
/// Sources (general guidance, not a diagnosis; a provider may set different
/// targets for a given pregnancy):
/// - ACOG Practice Bulletin No. 222, "Gestational Hypertension and
///   Preeclampsia" (2020): systolic >= 140 or diastolic >= 90 on two
///   occasions at least 4 hours apart after 20 weeks is hypertension in
///   pregnancy; systolic >= 160 or diastolic >= 110 is the severe range and
///   needs prompt evaluation.
/// - ACC/AHA 2017 adult guideline: >= 120 systolic or >= 80 diastolic is
///   above the normal range ("elevated").
/// - < 90 systolic or < 60 diastolic is the usual general-adult low cutoff.
///   Pressure often dips in the second trimester, so low is informational.
public enum BPThreshold {
    public static let severeSystolic = 160
    public static let severeDiastolic = 110
    public static let highSystolic = 140
    public static let highDiastolic = 90
    public static let elevatedSystolic = 120
    public static let elevatedDiastolic = 80
    public static let lowSystolic = 90
    public static let lowDiastolic = 60

    /// ACOG: two high readings "at least 4 hours apart".
    public static let confirmationGap: TimeInterval = TimeInterval(4 * 60 * 60)
    /// App choice, not ACOG: how far back an earlier high reading still
    /// counts as the first of the two.
    public static let confirmationWindow: TimeInterval = TimeInterval(7 * 24 * 60 * 60)

    /// Plausible entry ranges, only to catch typos.
    public static let systolicRange = 60...260
    public static let diastolicRange = 30...160
    public static let pulseRange = 30...220
}

/// Symptoms that, together with a raised reading, mean "call now".
/// Source: ACOG patient education on preeclampsia warning signs.
public enum BPWarning {
    public static let symptoms: [String] = [
        "a severe headache that doesn't go away",
        "changes in vision, such as blurring or seeing spots",
        "pain in the upper belly, usually on the right side",
        "sudden swelling of the face or hands",
        "shortness of breath",
    ]

    public static var symptomSentence: String {
        "Call your provider or emergency services right away if you also have " + symptoms.joined(separator: ", ") + "."
    }
}

public enum BPArm: String, CaseIterable, Sendable, Identifiable {
    case left, right
    public var id: Self { self }
    public var title: String { self == .left ? "Left arm" : "Right arm" }
}

public enum BPPosition: String, CaseIterable, Sendable, Identifiable {
    case sitting, lying, standing
    public var id: Self { self }
    public var title: String {
        switch self {
        case .sitting: "Sitting"
        case .lying: "Lying down"
        case .standing: "Standing"
        }
    }
}

/// Value snapshot of one reading.
public struct BPRecord: Hashable, Sendable {
    public var systolic: Int
    public var diastolic: Int
    public var pulse: Int?
    public var measuredAt: Date

    public init(systolic: Int, diastolic: Int, pulse: Int? = nil, measuredAt: Date) {
        self.systolic = systolic
        self.diastolic = diastolic
        self.pulse = pulse
        self.measuredAt = measuredAt
    }

    public var category: BPCategory {
        BPCategory.classify(systolic: systolic, diastolic: diastolic)
    }
}

/// Ordered from lowest to most serious `rawValue`, so `>= .high` works.
public enum BPCategory: Int, Comparable, CaseIterable, Sendable {
    case low, normal, elevated, high, severe

    public static func < (lhs: Self, rhs: Self) -> Bool { lhs.rawValue < rhs.rawValue }

    /// The higher of the two numbers decides.
    public static func classify(systolic: Int, diastolic: Int) -> BPCategory {
        if systolic >= BPThreshold.severeSystolic || diastolic >= BPThreshold.severeDiastolic { return .severe }
        if systolic >= BPThreshold.highSystolic || diastolic >= BPThreshold.highDiastolic { return .high }
        if systolic >= BPThreshold.elevatedSystolic || diastolic >= BPThreshold.elevatedDiastolic { return .elevated }
        if systolic < BPThreshold.lowSystolic || diastolic < BPThreshold.lowDiastolic { return .low }
        return .normal
    }

    public var title: String {
        switch self {
        case .low: "Lower than usual"
        case .normal: "In the usual range"
        case .elevated: "Higher than ideal"
        case .high: "High"
        case .severe: "Severe range"
        }
    }
}

/// Plain-language read of one reading. Not a diagnosis.
public struct BPAssessment: Equatable, Sendable {
    public let category: BPCategory
    /// A second high reading at least 4 hours from an earlier one.
    public let isConfirmedHigh: Bool
    public let summary: String
    public let recommendations: [String]

    /// Severe-range readings need same-day (prompt) medical contact.
    public var isUrgent: Bool { category == .severe }
    /// Whether to show the warning-symptoms sentence.
    public var showsWarningSymptoms: Bool { category >= .high }
}

public enum BPAssessor {
    /// Assesses `record` in light of earlier readings in `history`
    /// (the record itself and later readings are ignored).
    public static func assess(_ record: BPRecord, among history: [BPRecord] = []) -> BPAssessment {
        let category = record.category
        let confirmed = category >= .high && hasEarlierHigh(before: record, in: history)

        switch category {
        case .severe:
            return BPAssessment(
                category: category, isConfirmedHigh: confirmed,
                summary: "This reading is in the severe range for pregnancy.",
                recommendations: [
                    "Rest for a few minutes, then recheck.",
                    "If it is still this high, call your provider or go to urgent care right away. Don't wait for your next visit.",
                ])
        case .high where confirmed:
            return BPAssessment(
                category: category, isConfirmedHigh: true,
                summary: "This is the second high reading at least 4 hours after an earlier one.",
                recommendations: [
                    "Call your provider today and tell them both readings.",
                    "Keep a record of your readings and any symptoms.",
                ])
        case .high:
            return BPAssessment(
                category: category, isConfirmedHigh: false,
                summary: "This reading is at or above 140/90.",
                recommendations: [
                    "Let your provider know about this reading.",
                    "Rest, then recheck in about 4 hours, or sooner if your provider told you to.",
                ])
        case .elevated:
            return BPAssessment(
                category: category, isConfirmedHigh: false,
                summary: "This is above the usual range but below 140/90.",
                recommendations: [
                    "Keep tracking at consistent times, seated and rested.",
                    "Mention a rising trend at your next visit, or sooner if you feel unwell.",
                ])
        case .normal:
            return BPAssessment(
                category: category, isConfirmedHigh: false,
                summary: "This is in the usual range.",
                recommendations: ["Keep checking as often as your provider advises."])
        case .low:
            return BPAssessment(
                category: category, isConfirmedHigh: false,
                summary: "This is lower than usual. Blood pressure often dips in the second trimester.",
                recommendations: [
                    "If you feel dizzy or faint, sit or lie down, and tell your provider.",
                    "Mention it at your next visit.",
                ])
        }
    }

    private static func hasEarlierHigh(before record: BPRecord, in history: [BPRecord]) -> Bool {
        history.contains { other in
            guard other.category >= .high else { return false }
            let gap = record.measuredAt.timeIntervalSince(other.measuredAt)
            return gap >= BPThreshold.confirmationGap && gap <= BPThreshold.confirmationWindow
        }
    }
}

public enum BPValidation {
    /// A message for a typo-level problem, or nil if the numbers are plausible.
    public static func message(systolic: Int, diastolic: Int, pulse: Int?) -> String? {
        if !BPThreshold.systolicRange.contains(systolic) {
            return "Systolic (top number) should be \(BPThreshold.systolicRange.lowerBound) to \(BPThreshold.systolicRange.upperBound)."
        }
        if !BPThreshold.diastolicRange.contains(diastolic) {
            return "Diastolic (bottom number) should be \(BPThreshold.diastolicRange.lowerBound) to \(BPThreshold.diastolicRange.upperBound)."
        }
        if systolic <= diastolic { return "The top number should be higher than the bottom number." }
        if let pulse, !BPThreshold.pulseRange.contains(pulse) {
            return "Pulse should be \(BPThreshold.pulseRange.lowerBound) to \(BPThreshold.pulseRange.upperBound)."
        }
        return nil
    }
}

/// Averages over the last N calendar days, today included.
public struct BPWindowSummary: Equatable, Sendable {
    public let count: Int
    public let averageSystolic: Int
    public let averageDiastolic: Int
    public let highestSystolic: Int
    public let highCount: Int
}

public enum BPTrend {
    /// Start of the window: midnight `days - 1` days before today.
    public static func windowStart(days: Int, now: Date, calendar: Calendar = .current) -> Date {
        let today = calendar.startOfDay(for: now)
        return calendar.date(byAdding: .day, value: -(max(1, days) - 1), to: today) ?? today
    }

    public static func window(_ records: [BPRecord], days: Int, now: Date, calendar: Calendar = .current) -> [BPRecord] {
        let start = windowStart(days: days, now: now, calendar: calendar)
        return records.filter { $0.measuredAt >= start && $0.measuredAt <= now }
            .sorted { $0.measuredAt < $1.measuredAt }
    }

    public static func summary(_ records: [BPRecord], days: Int, now: Date, calendar: Calendar = .current) -> BPWindowSummary? {
        let inWindow = window(records, days: days, now: now, calendar: calendar)
        guard !inWindow.isEmpty else { return nil }
        let n = Double(inWindow.count)
        let systolic = Double(inWindow.reduce(0) { $0 + $1.systolic }) / n
        let diastolic = Double(inWindow.reduce(0) { $0 + $1.diastolic }) / n
        return BPWindowSummary(
            count: inWindow.count,
            averageSystolic: Int(systolic.rounded()),
            averageDiastolic: Int(diastolic.rounded()),
            highestSystolic: inWindow.map(\.systolic).max() ?? 0,
            highCount: inWindow.filter { $0.category >= .high }.count)
    }
}

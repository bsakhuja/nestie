import NestieCore
import SwiftUI

extension HistoryKind {
    /// Shape differs per tracker so markers never rely on color alone.
    var symbol: String {
        switch self {
        case .feed: "circle.fill"
        case .diaper: "drop.fill"
        case .sleep: "moon.fill"
        case .contraction: "triangle.fill"
        case .bloodPressure: "heart.fill"
        }
    }

    var tint: Color {
        switch self {
        case .feed: .orange
        case .diaper: .teal
        case .sleep: .indigo
        case .contraction: .purple
        case .bloodPressure: .pink
        }
    }
}

extension MarkerLevel {
    /// Busier days draw darker.
    var opacity: Double {
        switch self {
        case .low: 0.4
        case .medium: 0.7
        case .high: 1
        }
    }
}

extension DaySummary {
    /// "8 feeds", "5 diapers", "9 hours 30 minutes of sleep"... for the
    /// trackers in `kinds` that have something on this day.
    func spokenParts(kinds: Set<HistoryKind>) -> [String] {
        HistoryKind.allCases.compactMap { kind in
            guard kinds.contains(kind), value(for: kind) > 0 else { return nil }
            switch kind {
            case .feed: return totals.feeds == 1 ? "1 feed" : "\(totals.feeds) feeds"
            case .diaper: return totals.diapers == 1 ? "1 diaper" : "\(totals.diapers) diapers"
            case .sleep: return "\(spokenDuration(sleep.total)) of sleep"
            case .contraction: return contractions == 1 ? "1 contraction" : "\(contractions) contractions"
            case .bloodPressure:
                let count = bloodPressureReadings == 1 ? "1 blood pressure reading" : "\(bloodPressureReadings) blood pressure readings"
                return (highestBloodPressure ?? .normal) >= .high ? count + ", including a high one" : count
            }
        }
    }
}

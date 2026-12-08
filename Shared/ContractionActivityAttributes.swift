import ActivityKit
import Foundation

/// Live Activity payload, compiled into both the app and the widget
/// extension (ActivityKit is iOS-only, so it isn't in NestieCore).
struct ContractionActivityAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable, Sendable {
        /// Start of the contraction in progress, if any.
        var activeStartedAt: Date?
        /// Start of the most recent contraction (active or finished).
        var lastStartedAt: Date?
        /// Duration of the most recent finished contraction.
        var lastDuration: TimeInterval?
        /// Start-to-start interval between the two most recent contractions.
        var lastInterval: TimeInterval?
        /// Contractions in the last 60 minutes.
        var countLastHour: Int
    }
}

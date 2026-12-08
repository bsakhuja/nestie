import Foundation

/// Thresholds for the "5-1-1" informational indicator.
///
/// Providers give different guidance (4-1-1, 3-1-1, earlier for a history of
/// fast labor, etc.), so every number lives here. Change `.standard`, or build
/// another rule and pass it to `ContractionStats`.
public struct FiveOneOneRule: Hashable, Sendable {
    /// Contractions must start at most this far apart (start-to-start).
    public var maxInterval: TimeInterval
    /// Each contraction must last at least this long.
    public var minDuration: TimeInterval
    /// The pattern must hold continuously for this long.
    public var sustainedFor: TimeInterval
    /// "About" 5 minutes: slack added to `maxInterval`.
    public var intervalTolerance: TimeInterval
    /// "About" 1 minute: slack subtracted from `minDuration`.
    public var durationTolerance: TimeInterval

    public init(
        maxInterval: TimeInterval,
        minDuration: TimeInterval,
        sustainedFor: TimeInterval,
        intervalTolerance: TimeInterval = 0,
        durationTolerance: TimeInterval = 0
    ) {
        self.maxInterval = maxInterval
        self.minDuration = minDuration
        self.sustainedFor = sustainedFor
        self.intervalTolerance = intervalTolerance
        self.durationTolerance = durationTolerance
    }

    /// 5 minutes apart or closer, about 1 minute long, for 1 hour.
    public static let standard = FiveOneOneRule(
        maxInterval: 5 * 60,
        minDuration: 60,
        sustainedFor: 60 * 60,
        intervalTolerance: 30,
        durationTolerance: 10
    )

    /// Effective upper bound for a qualifying interval.
    public var intervalLimit: TimeInterval { maxInterval + intervalTolerance }
    /// Effective lower bound for a qualifying duration.
    public var durationFloor: TimeInterval { minDuration - durationTolerance }

    /// Short label such as "5-1-1".
    public var label: String {
        "\(Int((maxInterval / 60).rounded()))-\(Int((minDuration / 60).rounded()))-\(Int((sustainedFor / 3600).rounded()))"
    }
}

/// Progress toward the rule. Informational only.
public struct FiveOneOneStatus: Hashable, Sendable {
    /// Finished contractions in the current qualifying streak.
    public var streakCount: Int
    /// Time from the first to the last start in the current streak.
    public var sustained: TimeInterval
    /// `sustained / rule.sustainedFor`, clamped to 0...1.
    public var progress: Double
    /// Whether the pattern has held for `rule.sustainedFor`.
    public var isMet: Bool

    public static let none = FiveOneOneStatus(streakCount: 0, sustained: 0, progress: 0, isMet: false)
}

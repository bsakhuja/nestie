import Foundation

/// Per-side nursing time for one breastfeed.
///
/// Finished segments are banked into `left` / `right`; the running segment
/// is `activeSide` since `activeSince`. Persisting these four values (not a
/// ticking counter) means the timer survives the app being killed, and the
/// elapsed time is always derived from the clock.
public struct NursingTimer: Hashable, Sendable {
    public private(set) var left: TimeInterval
    public private(set) var right: TimeInterval
    public private(set) var activeSide: BreastSide?
    public private(set) var activeSince: Date?
    /// The most recent side nursed on, running or finished.
    public private(set) var lastSide: BreastSide?

    public init(
        left: TimeInterval = 0,
        right: TimeInterval = 0,
        activeSide: BreastSide? = nil,
        activeSince: Date? = nil,
        lastSide: BreastSide? = nil
    ) {
        self.left = max(0, left)
        self.right = max(0, right)
        // A side without a start time (or vice versa) can't be timed; treat
        // it as stopped rather than guess.
        if let activeSide, let activeSince {
            self.activeSide = activeSide
            self.activeSince = activeSince
        } else {
            self.activeSide = nil
            self.activeSince = nil
        }
        self.lastSide = self.activeSide ?? lastSide
    }

    public static func started(on side: BreastSide, at date: Date) -> NursingTimer {
        NursingTimer(activeSide: side, activeSince: date)
    }

    public var isRunning: Bool { activeSide != nil }

    public func duration(of side: BreastSide, at now: Date) -> TimeInterval {
        let banked = side == .left ? left : right
        guard side == activeSide, let activeSince else { return banked }
        return banked + max(0, now.timeIntervalSince(activeSince))
    }

    public func total(at now: Date) -> TimeInterval {
        duration(of: .left, at: now) + duration(of: .right, at: now)
    }

    /// Starts timing `side`, banking any running side first. Starting the
    /// side that's already running is a no-op.
    public mutating func start(_ side: BreastSide, at now: Date) {
        guard side != activeSide else { return }
        bank(at: now)
        activeSide = side
        activeSince = now
        lastSide = side
    }

    /// Moves the running segment to the other side. No-op when stopped.
    public mutating func switchSide(at now: Date) {
        guard let side = activeSide else { return }
        start(side.other, at: now)
    }

    public mutating func stop(at now: Date) {
        bank(at: now)
        activeSide = nil
        activeSince = nil
    }

    /// Replaces the banked totals (manual edit). Only valid while stopped,
    /// so a running segment is never double-counted.
    public mutating func setBanked(left: TimeInterval, right: TimeInterval) {
        guard !isRunning else { return }
        self.left = max(0, left)
        self.right = max(0, right)
    }

    private mutating func bank(at now: Date) {
        guard let side = activeSide, let activeSince else { return }
        // Clamped so a clock change backwards can't subtract time.
        let elapsed = max(0, now.timeIntervalSince(activeSince))
        switch side {
        case .left: left += elapsed
        case .right: right += elapsed
        }
    }
}

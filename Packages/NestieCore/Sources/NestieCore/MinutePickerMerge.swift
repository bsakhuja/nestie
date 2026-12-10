import Foundation

/// Reconciles a minute-precision picker value with the full-precision date it
/// edits.
///
/// SwiftUI's `DatePicker` (`.hourAndMinute`) can't show or set seconds, and
/// when the user spins it, it emits a date with seconds zeroed. Writing that
/// straight back would silently shift a contraction by up to 59.999 s, which
/// skews durations, intervals and the 5-1-1 rule.
///
/// The rule: take the minute the user picked, keep the sub-minute offset
/// (seconds + fractional seconds) of the value being edited. A nudge of
/// +2 min on 10:03:27.4 gives 10:05:27.4, so durations change by exactly what
/// the user dialled in.
public enum MinutePickerMerge {
    /// - Parameters:
    ///   - picked: The value the picker emitted.
    ///   - original: The full-precision value being edited.
    ///   - limit: Optional upper bound (usually "now"). If the merge lands in
    ///     the same minute as `limit` but past it (because the kept seconds
    ///     are later than the current second), it's clamped to `limit`, so
    ///     picking the current minute doesn't produce a "future" date. A
    ///     picked minute that is itself in the future is left alone for
    ///     validation to reject.
    public static func merge(_ picked: Date, keepingSecondsOf original: Date, notAfter limit: Date? = nil) -> Date {
        let merged = Date(timeIntervalSinceReferenceDate: minuteFloor(picked) + subMinute(original))
        if let limit, merged > limit, minuteFloor(merged) == minuteFloor(limit) {
            return limit
        }
        return merged
    }

    // The reference date (2001-01-01 00:00:00 UTC) is minute-aligned and every
    // current time zone offset is a whole number of minutes, so flooring the
    // absolute interval matches the wall-clock minute in any zone. Avoiding
    // Calendar also sidesteps DST-gap adjustments.
    static func minuteFloor(_ date: Date) -> TimeInterval {
        (date.timeIntervalSinceReferenceDate / 60).rounded(.down) * 60
    }

    static func subMinute(_ date: Date) -> TimeInterval {
        date.timeIntervalSinceReferenceDate - minuteFloor(date)
    }
}

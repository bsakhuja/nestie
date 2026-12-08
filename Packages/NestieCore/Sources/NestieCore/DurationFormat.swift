import Foundation

/// Compact clock-style formatting ("0:45", "1:05", "1:02:03") that reads well
/// at a glance and in monospaced digits. Not localized; for spoken output use
/// `Duration.UnitsFormatStyle` in the UI layer.
public enum DurationFormat {
    public static func clock(_ interval: TimeInterval) -> String {
        let total = max(0, Int(interval.rounded(.down)))
        let hours = total / 3600
        let minutes = (total % 3600) / 60
        let seconds = total % 60
        if hours > 0 {
            return String(format: "%d:%02d:%02d", hours, minutes, seconds)
        }
        return String(format: "%d:%02d", minutes, seconds)
    }
}

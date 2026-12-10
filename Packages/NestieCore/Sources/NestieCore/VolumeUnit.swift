import Foundation

/// Display unit for bottle volumes. Storage is always millilitres, so
/// switching units never rewrites data.
///
/// Raw values are persisted (AppStorage), so don't rename them.
public enum VolumeUnit: String, CaseIterable, Sendable, Identifiable {
    case milliliters, ounces

    /// US fluid ounce.
    public static let millilitersPerOunce = 29.5735

    public var id: Self { self }

    public static func `default`(for locale: Locale) -> VolumeUnit {
        locale.measurementSystem == .us ? .ounces : .milliliters
    }

    public var title: String {
        switch self {
        case .milliliters: "Milliliters (mL)"
        case .ounces: "Ounces (oz)"
        }
    }

    public var symbol: String {
        switch self {
        case .milliliters: "mL"
        case .ounces: "oz"
        }
    }

    /// Stepper increment, in this unit.
    public var step: Double {
        switch self {
        case .milliliters: 10
        case .ounces: 0.5
        }
    }

    /// Stepper range, in this unit.
    public var range: ClosedRange<Double> {
        switch self {
        case .milliliters: 0...500
        case .ounces: 0...16
        }
    }

    /// Amount offered for a first bottle, in this unit.
    public var defaultAmount: Double {
        switch self {
        case .milliliters: 90
        case .ounces: 3
        }
    }

    public func fromML(_ ml: Double) -> Double {
        switch self {
        case .milliliters: ml
        case .ounces: ml / Self.millilitersPerOunce
        }
    }

    public func toML(_ value: Double) -> Double {
        switch self {
        case .milliliters: value
        case .ounces: value * Self.millilitersPerOunce
        }
    }

    /// Rounds a value in this unit to the nearest step, so a stored 90 mL
    /// reads as 3 oz rather than 3.04.
    public func snapped(_ value: Double) -> Double {
        (value / step).rounded() * step
    }

    /// "90 mL", "3 oz", "3.5 oz".
    public func format(ml: Double) -> String {
        "\(formatNumber(snapped(fromML(ml)))) \(symbol)"
    }

    public func formatNumber(_ value: Double) -> String {
        value == value.rounded() ? String(Int(value)) : String(format: "%.1f", value)
    }
}

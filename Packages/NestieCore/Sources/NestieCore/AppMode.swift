import Foundation

/// A top-level area of the app that can own a tab. Raw values are stable
/// identifiers; keep them in sync with nothing else (the app maps its tabs
/// to these explicitly).
public enum Feature: String, CaseIterable, Sendable {
    case contractions, feed, diapers, sleep, milestones, appointments, symptoms, bloodPressure
}

/// Which phase of the journey the app is focused on. Drives which feature
/// tabs are shown, to cut visual clutter. Data is never hidden or deleted by
/// switching modes; only navigation changes.
///
/// Raw values are persisted (AppStorage), so don't rename them.
public enum AppMode: String, CaseIterable, Sendable, Identifiable {
    case pregnancy
    case afterBirth
    case both

    public var id: Self { self }

    /// Default for a fresh install: the contraction timer is the only
    /// shipped feature and it is a pregnancy-mode feature.
    public static let `default`: AppMode = .pregnancy

    public var title: String {
        switch self {
        case .pregnancy: "Pregnancy"
        case .afterBirth: "After birth"
        case .both: "Both"
        }
    }

    /// Features owned by each phase. Appointments are shared: prenatal visits
    /// before birth, paediatric visits after.
    private var features: Set<Feature> {
        switch self {
        case .pregnancy: [.contractions, .bloodPressure, .appointments, .symptoms]
        case .afterBirth: [.feed, .diapers, .sleep, .milestones, .appointments]
        case .both: Set(Feature.allCases)
        }
    }

    public func includes(_ feature: Feature) -> Bool {
        features.contains(feature)
    }
}

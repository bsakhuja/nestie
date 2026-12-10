import Foundation

// Raw values of every enum here are persisted on SwiftData models (as
// strings, for simple predicates and a future CKRecord mapping), so don't
// rename them.

public enum FeedKind: String, CaseIterable, Sendable, Identifiable {
    case breast, bottle

    public var id: Self { self }

    public var title: String {
        switch self {
        case .breast: "Breast"
        case .bottle: "Bottle"
        }
    }
}

public enum BreastSide: String, CaseIterable, Sendable, Identifiable {
    case left, right

    public var id: Self { self }

    public var other: BreastSide { self == .left ? .right : .left }

    public var title: String { self == .left ? "Left" : "Right" }

    public var initial: String { self == .left ? "L" : "R" }

    /// Unambiguous label for buttons and timers: "Left breast".
    public var breastTitle: String { "\(title) breast" }

    /// Side to offer first for the next nursing session: alternate from the
    /// side used last. A default only; both sides are always one tap away.
    public static func suggestedStart(afterLastSide lastSide: BreastSide?) -> BreastSide {
        lastSide?.other ?? .left
    }
}

public enum BottleContent: String, CaseIterable, Sendable, Identifiable {
    case breastMilk, formula

    public var id: Self { self }

    public var title: String {
        switch self {
        case .breastMilk: "Breast milk"
        case .formula: "Formula"
        }
    }
}

public enum DiaperKind: String, CaseIterable, Sendable, Identifiable {
    case wet, dirty, both

    public var id: Self { self }

    public var isWet: Bool { self != .dirty }
    public var isDirty: Bool { self != .wet }

    public var title: String {
        switch self {
        case .wet: "Wet"
        case .dirty: "Dirty"
        case .both: "Wet + dirty"
        }
    }
}

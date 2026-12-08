import Foundation
import SwiftUI

/// Injectable "now". Views read it from the environment so previews and UI
/// tests can pin time; the stats types take an explicit `Date`.
struct AppClock: Sendable {
    var now: @Sendable () -> Date

    static let system = AppClock { Date() }

    static func fixed(_ date: Date) -> AppClock { AppClock { date } }
}

extension EnvironmentValues {
    @Entry var clock: AppClock = .system
}

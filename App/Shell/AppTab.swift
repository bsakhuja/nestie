import NestieCore
import SwiftUI

/// Every planned feature has a tab case now; unbuilt ones are hidden by
/// `isAvailable` so later phases only flip a flag and supply a view.
enum AppTab: String, CaseIterable, Identifiable {
    case today, contractions, bloodPressure, feed, diapers, sleep, history, milestones, appointments, symptoms, settings

    var id: Self { self }

    var isAvailable: Bool {
        switch self {
        case .today, .contractions, .bloodPressure, .feed, .diapers, .sleep, .history, .settings: true
        case .milestones, .appointments, .symptoms: false
        }
    }

    /// The feature gating this tab by `AppMode`; nil means always shown.
    var feature: Feature? {
        switch self {
        case .contractions: .contractions
        case .bloodPressure: .bloodPressure
        case .feed: .feed
        case .diapers: .diapers
        case .sleep: .sleep
        case .milestones: .milestones
        case .appointments: .appointments
        case .symptoms: .symptoms
        case .today, .history, .settings: nil
        }
    }

    /// AppStorage keys: comma-separated raw values. Device-local, never synced.
    static let hiddenStorageKey = "hiddenTabs"
    static let orderStorageKey = "tabOrder"

    /// Today is always first. Settings can be moved but never hidden.
    static let pinnedFirst: [AppTab] = [.today]
    static let required: [AppTab] = [.settings]

    var isPinned: Bool { Self.pinnedFirst.contains(self) }
    var isRequired: Bool { Self.required.contains(self) }

    static func decode(_ raw: String) -> [AppTab] {
        TabLayout.parse(raw).compactMap(AppTab.init(rawValue:))
    }

    static func encode(_ tabs: [AppTab]) -> String {
        TabLayout.encode(tabs.map(\.rawValue))
    }

    /// Tabs the mode allows (and that are built), before user customisation.
    static func availableTabs(mode: AppMode, includeUnavailable: Bool = false) -> [AppTab] {
        allCases.filter { ($0.isAvailable || includeUnavailable) && $0.isVisible(in: mode) }
    }

    /// The tab bar: mode decides what is available, the hidden set and order
    /// from Settings apply within that.
    static func visibleTabs(mode: AppMode, hiddenRaw: String, orderRaw: String, includeUnavailable: Bool = false) -> [AppTab] {
        TabLayout.resolve(
            available: availableTabs(mode: mode, includeUnavailable: includeUnavailable),
            pinnedFirst: pinnedFirst,
            required: required,
            hidden: Set(decode(hiddenRaw)),
            order: decode(orderRaw)
        )
    }

    func isVisible(in mode: AppMode) -> Bool {
        feature.map(mode.includes) ?? true
    }

    var title: String {
        switch self {
        case .today: "Today"
        case .contractions: "Contractions"
        case .bloodPressure: "Blood pressure"
        case .feed: "Feed"
        case .diapers: "Diapers"
        case .sleep: "Sleep"
        case .history: "History"
        case .milestones: "Milestones"
        case .appointments: "Appointments"
        case .symptoms: "Symptoms"
        case .settings: "Settings"
        }
    }

    var systemImage: String {
        switch self {
        case .today: "house"
        case .contractions: "timer"
        case .bloodPressure: "waveform.path.ecg"
        case .feed: "waterbottle"
        case .diapers: "drop"
        case .sleep: "moon.zzz"
        case .history: "calendar.badge.clock"
        case .milestones: "star"
        case .appointments: "calendar"
        case .symptoms: "list.bullet.clipboard"
        case .settings: "gearshape"
        }
    }

    @MainActor @ViewBuilder
    var content: some View {
        switch self {
        case .today: TodayView()
        case .contractions: ContractionsView()
        case .bloodPressure: BloodPressureView()
        case .feed: FeedView()
        case .diapers: DiaperView()
        case .sleep: SleepView()
        case .history: HistoryView()
        case .settings: SettingsView()
        case .milestones, .appointments, .symptoms: ComingSoonView(tab: self)
        }
    }
}

struct ComingSoonView: View {
    let tab: AppTab

    var body: some View {
        ContentUnavailableView(tab.title, systemImage: tab.systemImage, description: Text("Coming later."))
    }
}

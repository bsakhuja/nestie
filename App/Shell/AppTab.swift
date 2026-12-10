import NestieCore
import SwiftUI

/// Every planned feature has a tab case now; unbuilt ones are hidden by
/// `isAvailable` so later phases only flip a flag and supply a view.
enum AppTab: String, CaseIterable, Identifiable {
    case today, contractions, bloodPressure, feed, diapers, sleep, milestones, appointments, symptoms, settings

    var id: Self { self }

    var isAvailable: Bool {
        switch self {
        case .today, .contractions, .bloodPressure, .feed, .diapers, .sleep, .settings: true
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
        case .today, .settings: nil
        }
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

import SwiftUI

/// Every planned feature has a tab case now; unbuilt ones are hidden by
/// `isAvailable` so later phases only flip a flag and supply a view.
enum AppTab: String, CaseIterable, Identifiable {
    case contractions, feed, sleep, milestones, appointments, symptoms

    var id: Self { self }

    var isAvailable: Bool {
        switch self {
        case .contractions: true
        case .feed, .sleep, .milestones, .appointments, .symptoms: false
        }
    }

    var title: String {
        switch self {
        case .contractions: "Contractions"
        case .feed: "Feed"
        case .sleep: "Sleep"
        case .milestones: "Milestones"
        case .appointments: "Appointments"
        case .symptoms: "Symptoms"
        }
    }

    var systemImage: String {
        switch self {
        case .contractions: "timer"
        case .feed: "drop"
        case .sleep: "moon.zzz"
        case .milestones: "star"
        case .appointments: "calendar"
        case .symptoms: "list.bullet.clipboard"
        }
    }

    @MainActor @ViewBuilder
    var content: some View {
        switch self {
        case .contractions: ContractionsView()
        case .feed, .sleep, .milestones, .appointments, .symptoms: ComingSoonView(tab: self)
        }
    }
}

struct ComingSoonView: View {
    let tab: AppTab

    var body: some View {
        ContentUnavailableView(tab.title, systemImage: tab.systemImage, description: Text("Coming later."))
    }
}

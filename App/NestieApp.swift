import SwiftData
import SwiftUI

@main
struct NestieApp: App {
    @UIApplicationDelegateAdaptor(NestieAppDelegate.self) private var appDelegate

    var body: some Scene {
        WindowGroup {
            RootView(showsUnavailableTabs: ProcessInfo.processInfo.arguments.contains("-showPlaceholderTabs"))
                .partnerJoinSheet()
                // Off until turned on in Settings (or `-enableSync`).
                .task { await SyncService.shared.startIfEnabled(localContainer: AppModelContainer.shared) }
        }
        .modelContainer(AppModelContainer.shared)
    }
}

/// One container per process. The UI and the Live Activity / Shortcuts
/// intents (which can launch the app in the background with no scene) must
/// share it so @Query sees intent writes immediately.
@MainActor
enum AppModelContainer {
    static let shared: ModelContainer = {
        let arguments = ProcessInfo.processInfo.arguments
        let container: ModelContainer
        do {
            // Launch arguments for simulator demos and UI tests:
            //   -inMemoryStore     don't touch the on-disk store
            //   -seedSampleData    fill with a realistic in-progress session
            //                      and two days of feeds and diapers
            container = try .nestie(inMemory: arguments.contains("-inMemoryStore"))
        } catch {
            // No recovery path that wouldn't risk the user's data; crash
            // loudly in development rather than silently start empty.
            fatalError("Failed to open the Nestie store: \(error)")
        }
        if arguments.contains("-seedSampleData") {
            PreviewData.seed(into: container.mainContext, scenario: .inProgress, now: .now)
            PreviewData.seedFeeding(into: container.mainContext, now: .now, nursingNow: false)
            PreviewData.seedBloodPressure(into: container.mainContext, now: .now)
        }
        return container
    }()
}

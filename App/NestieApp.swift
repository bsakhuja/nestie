import SwiftData
import SwiftUI

@main
struct NestieApp: App {
    private let container: ModelContainer

    init() {
        let arguments = ProcessInfo.processInfo.arguments
        do {
            // Launch arguments for simulator demos and UI tests:
            //   -inMemoryStore     don't touch the on-disk store
            //   -seedSampleData    fill with a realistic in-progress session
            container = try .nestie(inMemory: arguments.contains("-inMemoryStore"))
        } catch {
            // No recovery path that wouldn't risk the user's data; crash
            // loudly in development rather than silently start empty.
            fatalError("Failed to open the Nestie store: \(error)")
        }
        if arguments.contains("-seedSampleData") {
            PreviewData.seed(into: container.mainContext, scenario: .inProgress, now: .now)
        }
    }

    var body: some Scene {
        WindowGroup {
            RootView(showsUnavailableTabs: ProcessInfo.processInfo.arguments.contains("-showPlaceholderTabs"))
        }
        .modelContainer(container)
    }
}

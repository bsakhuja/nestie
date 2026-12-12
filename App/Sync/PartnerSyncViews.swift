import CloudKit
import SwiftUI
import UIKit

/// Settings section: turn sync on, set your name, invite or leave.
struct PartnerSyncSection: View {
    @AppStorage(SyncSettings.enabledKey) private var enabled = false
    @AppStorage(AuthorName.defaultsKey) private var name = ""
    @AppStorage(SyncSettings.sharedOwnerDisplayKey) private var sharedOwnerName = ""
    @State private var service = SyncService.shared
    @State private var preparing = false
    @State private var confirmLeave = false

    var body: some View {
        Section {
            Toggle("Sync with iCloud", isOn: $enabled)
                .onChange(of: enabled) { _, newValue in
                    Task { await service.setEnabled(newValue) }
                }

            if enabled {
                TextField("Your name", text: $name)
                    .textContentType(.givenName)
                    // Only on submit: a per-keystroke stamp would label old entries "B".
                    .onSubmit { Task { await service.backfillAuthorIfNeeded() } }

                LabeledContent("Status") { StatusText(state: service.state) }

                switch service.role {
                case .owner:
                    Button {
                        Task { await invite() }
                    } label: {
                        if preparing { ProgressView() } else { Text("Invite partner") }
                    }
                    .disabled(preparing)
                case .participant:
                    LabeledContent("Sharing with", value: sharedOwnerName.isEmpty ? "your partner" : sharedOwnerName)
                    Button("Leave shared data", role: .destructive) { confirmLeave = true }
                }

                Button("Sync now") { Task { await service.syncNow() } }

                #if DEBUG
                Button("Join with copied link (debug)") {
                    if let url = UIPasteboard.general.url
                        ?? UIPasteboard.general.string.flatMap({ URL(string: $0.trimmingCharacters(in: .whitespacesAndNewlines)) }) {
                        Task { await service.receiveLink(url) }
                    } else {
                        service.lastError = "Copy the invitation link first."
                    }
                }
                #endif
            }
        } header: {
            Text("Partner sync")
        } footer: {
            VStack(alignment: .leading, spacing: 4) {
                Text(footer)
                if let error = service.lastError {
                    Text(error).foregroundStyle(.red)
                }
            }
        }
        .confirmationDialog("Leave shared data?", isPresented: $confirmLeave, titleVisibility: .visible) {
            Button("Leave", role: .destructive) { Task { await service.leaveShared() } }
        } message: {
            Text("Entries already on this device stay here. You'll stop receiving updates.")
        }
    }

    private var footer: String {
        switch (enabled, service.role) {
        case (false, _):
            "Keeps your entries in your iCloud and lets you share them with a partner. Off by default."
        case (true, .owner):
            "Entries sync to your iCloud. Invite a partner to log and see the same data on their phone."
        case (true, .participant):
            "You're logging into your partner's shared data."
        }
    }

    private func invite() async {
        preparing = true
        defer { preparing = false }
        do {
            let share = try await service.prepareShare()
            SharePresenter.present(share: share, container: service.shareContainer())
            service.lastError = nil
        } catch {
            service.lastError = "Couldn't prepare the invitation: \(error.localizedDescription)"
        }
    }
}

/// Presents UIKit's invite UI (pick a person, set permission, see
/// participants, stop sharing) from the top view controller, as Apple's
/// CloudKit sharing sample does. Embedding it in a SwiftUI sheet via
/// UIViewControllerRepresentable has been reported to break sharing through
/// Messages ("Unable to start collaboration", forums thread 716422).
@MainActor
enum SharePresenter {
    private static let delegate = SharingDelegate()

    static func present(share: CKShare, container: CKContainer) {
        guard let top = topViewController() else {
            SyncService.shared.lastError = "Couldn't open the sharing screen."
            return
        }
        let controller = UICloudSharingController(share: share, container: container)
        controller.availablePermissions = [.allowReadWrite, .allowPrivate]
        controller.delegate = delegate
        top.present(controller, animated: true)
    }

    private static func topViewController() -> UIViewController? {
        let scene = UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .first { $0.activationState == .foregroundActive }
        var top = scene?.windows.first(where: \.isKeyWindow)?.rootViewController
        while let presented = top?.presentedViewController { top = presented }
        return top
    }

    private final class SharingDelegate: NSObject, UICloudSharingControllerDelegate {
        func itemTitle(for csc: UICloudSharingController) -> String? { "Nestie" }

        func cloudSharingController(_ csc: UICloudSharingController, failedToSaveShareWithError error: Error) {
            Task { @MainActor in
                SyncService.shared.lastError = "Sharing failed: \(error.localizedDescription)"
            }
        }
    }
}

/// Shown when an invitation link is opened.
struct JoinSheet: View {
    let pending: PendingJoin
    @AppStorage(AuthorName.defaultsKey) private var name = ""
    @State private var replace = false

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Text("\(pending.ownerName) invited you to share their Nestie. Entries from both of you will appear on both phones.")
                }
                Section("Your name") {
                    TextField("Name shown on your entries", text: $name)
                        .textContentType(.givenName)
                }
                Section {
                    Picker("Entries already on this phone", selection: $replace) {
                        Text("Keep and add to shared").tag(false)
                        Text("Replace with shared").tag(true)
                    }
                    .pickerStyle(.inline)
                    .labelsHidden()
                } header: {
                    Text("Your existing entries")
                } footer: {
                    Text(replace
                        ? "Entries on this phone are deleted and you see only the shared data."
                        : "Entries on this phone are uploaded to the shared data. If you both logged the same event, you'll see it twice.")
                }
            }
            .navigationTitle("Join")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Not now") { SyncService.shared.cancelJoin() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Join") { Task { await SyncService.shared.confirmJoin(replaceLocal: replace) } }
                        .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
        }
    }
}

extension View {
    /// Presents `JoinSheet` when an invitation arrives.
    func partnerJoinSheet() -> some View {
        modifier(JoinSheetModifier())
    }
}

private struct JoinSheetModifier: ViewModifier {
    @State private var service = SyncService.shared

    func body(content: Content) -> some View {
        content.sheet(isPresented: Binding(
            get: { service.pendingJoin != nil },
            set: { if !$0 { service.cancelJoin() } }
        )) {
            if let pending = service.pendingJoin {
                JoinSheet(pending: pending)
            }
        }
    }
}

private struct StatusText: View {
    let state: SyncState

    var body: some View {
        switch state {
        case .off: Text("Off")
        case .starting: Text("Starting…")
        case .syncing: Text("Syncing…")
        case .upToDate(let date):
            Text("Up to date, \(date.formatted(.relative(presentation: .named)))")
        case .noAccount: Text("Sign in to iCloud").foregroundStyle(.orange)
        case .error(let message): Text(message).foregroundStyle(.red).lineLimit(2)
        }
    }
}

import Foundation
import NestieCore
import SwiftUI
import UIKit

/// Share-sheet payload, rendered only when the user picks a share action.
///
/// This replaced two `ShareLink`s inside the toolbar `Menu`: SwiftUI
/// resolved their Transferable/preview machinery while the menu opened,
/// which made it laggy and logged "updateVisibleMenuWithBlock while no
/// context menu is visible". Plain buttons keep the menu cheap, and the
/// export runs on tap.
///
/// CSV goes out as a real `.csv` file so Mail, Files and Messages attach it.
struct ContractionShareRequest: Identifiable {
    enum Format { case text, csv }

    let id = UUID()
    let format: Format
    let samples: [ContractionSample]
    let rule: FiveOneOneRule

    /// Falls back to sharing the CSV text inline if the temp file can't be written.
    func activityItems(now: Date = .now) -> [Any] {
        switch format {
        case .text:
            let stats = ContractionStats(contractions: samples, now: now, rule: rule)
            return [ContractionExport.plainText(samples, stats: stats, rule: rule)]
        case .csv:
            let csv = ContractionExport.csv(samples)
            let url = FileManager.default.temporaryDirectory.appendingPathComponent("contractions.csv")
            do {
                try Data(csv.utf8).write(to: url, options: .atomic)
                return [url]
            } catch {
                return [csv]
            }
        }
    }
}

/// Thin wrapper over the system share sheet.
struct ActivityView: UIViewControllerRepresentable {
    let items: [Any]

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }

    func updateUIViewController(_ controller: UIActivityViewController, context: Context) {}
}

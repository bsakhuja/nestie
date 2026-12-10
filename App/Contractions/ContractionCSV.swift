import CoreTransferable
import Foundation
import NestieCore
import UniformTypeIdentifiers

/// Share-sheet payload. Holds a cheap value snapshot and renders the text or
/// CSV only when the user actually shares, not every time the toolbar menu
/// is rebuilt (the export uses several DateFormatters).
///
/// CSV goes out as a real `.csv` file so Mail, Files and Messages attach it.
struct ContractionShareItem: Transferable, Sendable {
    enum Format: Sendable { case text, csv }

    let samples: [ContractionSample]
    let rule: FiveOneOneRule
    let format: Format

    static var transferRepresentation: some TransferRepresentation {
        DataRepresentation(exportedContentType: .commaSeparatedText) { item in
            Data(ContractionExport.csv(item.samples).utf8)
        }
        .suggestedFileName("contractions.csv")
        .exportingCondition { $0.format == .csv }

        ProxyRepresentation { item in
            let stats = ContractionStats(contractions: item.samples, now: .now, rule: item.rule)
            return ContractionExport.plainText(item.samples, stats: stats, rule: item.rule)
        }
        .exportingCondition { $0.format == .text }
    }
}

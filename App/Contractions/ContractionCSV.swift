import CoreTransferable
import UniformTypeIdentifiers

/// Lets ShareLink hand a real `.csv` file to the share sheet, so Mail,
/// Files and Messages attach it instead of pasting text.
struct ContractionCSV: Transferable, Sendable {
    let text: String

    static var transferRepresentation: some TransferRepresentation {
        DataRepresentation(exportedContentType: .commaSeparatedText) { csv in
            Data(csv.text.utf8)
        }
        .suggestedFileName("contractions.csv")
    }
}

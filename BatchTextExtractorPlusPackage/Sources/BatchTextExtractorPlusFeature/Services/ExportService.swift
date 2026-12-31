import AppKit
import Foundation
import UniformTypeIdentifiers

public enum ExportError: Error, Sendable {
    case writeFailed(String)
}

/// CSV writer for the BatchTextExtractorPlus schema. Columns are filterable so the
/// caller can include only the fields the user has enabled in the inspector.
@MainActor
public enum ExportService {

    /// Show NSSavePanel and write `rows` to the selected URL. Returns nil if cancelled.
    public static func exportCSV(
        rows: [BatchRow],
        columns: [CSVColumn],
        locationPrecision: LocationPrecision = .decimal
    ) throws -> URL? {
        let panel = NSSavePanel()
        panel.title = "Export CSV"
        panel.allowedContentTypes = [.commaSeparatedText]
        panel.nameFieldStringValue = defaultFilename()
        panel.canCreateDirectories = true
        guard panel.runModal() == .OK, let url = panel.url else { return nil }

        let csv = renderCSV(rows: rows, columns: columns, locationPrecision: locationPrecision)
        do {
            try csv.write(to: url, atomically: true, encoding: .utf8)
        } catch {
            throw ExportError.writeFailed(error.localizedDescription)
        }
        return url
    }

    static func renderCSV(
        rows: [BatchRow],
        columns: [CSVColumn],
        locationPrecision: LocationPrecision = .decimal
    ) -> String {
        guard !columns.isEmpty else { return "" }
        var lines: [String] = []
        lines.append(columns.map { escape($0.header) }.joined(separator: ","))
        for row in rows {
            let fields = columns.map { escape($0.value(for: row, locationPrecision: locationPrecision)) }
            lines.append(fields.joined(separator: ","))
        }
        return lines.joined(separator: "\n") + "\n"
    }

    /// RFC 4180-style escape: wrap in quotes if the field contains comma, quote, CR, or LF.
    /// Internal quotes are doubled.
    static func escape(_ field: String) -> String {
        let needsQuoting = field.contains(",") ||
                           field.contains("\"") ||
                           field.contains("\n") ||
                           field.contains("\r")
        if needsQuoting {
            let escaped = field.replacingOccurrences(of: "\"", with: "\"\"")
            return "\"\(escaped)\""
        }
        return field
    }

    private static func defaultFilename() -> String {
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd-HHmm"
        f.locale = Locale(identifier: "en_US_POSIX")
        return "BatchTextExtractor-\(f.string(from: Date())).csv"
    }
}

import Foundation
import Observation

/// Top-level UI state for the app shell. Owns the imported batch, the current region,
/// the last produced rows, and inspector preferences. Phase 1: sequential OCR.
@MainActor
@Observable
public final class AppState {

    public var items: [ImageItem] = []
    public var selectedItemID: ImageItem.ID?
    public var region: RegionRect?
    public var rows: [BatchRow] = []
    public var isProcessing: Bool = false
    public var lastError: String?
    public var progressDone: Int = 0
    public var progressTotal: Int = 0
    private var batchTask: Task<Void, Never>?

    /// Enabled columns for both preview and export (persisted). Default: all columns.
    public var enabledColumns: Set<CSVColumn> = AppState.loadEnabledColumns() {
        didSet {
            let raw = enabledColumns.map(\.rawValue).sorted().joined(separator: ",")
            UserDefaults.standard.set(raw, forKey: Self.enabledColumnsKey)
        }
    }

    /// How latitude/longitude are formatted in the preview and CSV (persisted).
    public var locationPrecision: LocationPrecision = AppState.loadLocationPrecision() {
        didSet { UserDefaults.standard.set(locationPrecision.rawValue, forKey: Self.locationPrecisionKey) }
    }

    private let ocr: OCRService

    public init(ocr: OCRService = OCRService()) {
        self.ocr = ocr
    }

    // MARK: - Computed

    public var representativeItem: ImageItem? {
        if let id = selectedItemID, let match = items.first(where: { $0.id == id }) {
            return match
        }
        return items.first
    }

    public var selectedRow: BatchRow? {
        guard let item = representativeItem else { return nil }
        return rows.first(where: { $0.item == item })
    }

    /// Columns in declaration order, filtered to those the user has enabled.
    public var orderedEnabledColumns: [CSVColumn] {
        CSVColumn.allCases.filter { enabledColumns.contains($0) }
    }

    public var canRun: Bool {
        !items.isEmpty && region != nil && !isProcessing
    }

    public var canExport: Bool {
        !rows.isEmpty && !orderedEnabledColumns.isEmpty && !isProcessing
    }

    public var canRerunSelected: Bool {
        representativeItem != nil && region != nil && !isProcessing
    }

    public var canCancel: Bool { isProcessing }

    // MARK: - Mutations

    public func addImageItems(_ newItems: [ImageItem]) {
        guard !newItems.isEmpty else { return }
        items = ImageImporter.dedup(items + newItems)
        if selectedItemID == nil { selectedItemID = items.first?.id }
        rows = []
    }

    public func clearRegion() {
        region = nil
    }

    public func clearBatch() {
        items = []
        selectedItemID = nil
        region = nil
        rows = []
    }

    public func toggleColumn(_ column: CSVColumn) {
        if enabledColumns.contains(column) {
            enabledColumns.remove(column)
        } else {
            enabledColumns.insert(column)
        }
    }

    /// Run OCR over every imported item with bounded concurrency, yielding rows + progress.
    /// Rows are appended as they complete so the sidebar status dots populate in real time;
    /// at stream end, `rows` is re-sorted to match `items` order for stable CSV export.
    public func runBatch() async {
        guard let region, !isProcessing else { return }
        let snapshot = items
        guard !snapshot.isEmpty else { return }

        isProcessing = true
        lastError = nil
        rows = []
        progressDone = 0
        progressTotal = snapshot.count

        let stream = BatchEngine.run(items: snapshot, region: region, ocr: ocr)

        let consumer = Task { [weak self] in
            for await event in stream {
                guard let self else { return }
                switch event {
                case .progress(let done, let total):
                    self.progressDone = done
                    self.progressTotal = total
                case .row(let row):
                    self.rows.append(row)
                }
            }
            guard let self else { return }
            let lookup = Dictionary(uniqueKeysWithValues: self.rows.map { ($0.item.id, $0) })
            self.rows = snapshot.compactMap { lookup[$0.id] }
            self.isProcessing = false
            self.batchTask = nil
        }
        batchTask = consumer
        await consumer.value
    }

    /// Cancel an in-flight batch. Already-completed rows stay in `rows`. Safe to call when idle.
    public func cancelBatch() {
        batchTask?.cancel()
    }

    /// Re-OCR only the currently-selected item with the current region. Replaces that
    /// one entry in `rows` (or appends if it wasn't there yet).
    public func rerunSelected() async {
        guard let item = representativeItem, let region, !isProcessing else { return }
        isProcessing = true
        lastError = nil
        defer { isProcessing = false }

        let outcome: BatchRow.Outcome
        do {
            let result = try await ocr.process(url: item.url, region: region)
            outcome = .success(result)
        } catch {
            outcome = .failure(error.localizedDescription)
        }
        let newRow = BatchRow(item: item, region: region, outcome: outcome)
        if let idx = rows.firstIndex(where: { $0.item == item }) {
            rows[idx] = newRow
        } else {
            rows.append(newRow)
        }
    }

    public func exportCSV() {
        do {
            _ = try ExportService.exportCSV(
                rows: rows,
                columns: orderedEnabledColumns,
                locationPrecision: locationPrecision
            )
        } catch {
            lastError = error.localizedDescription
        }
    }

    // MARK: - UserDefaults helpers

    private static let enabledColumnsKey = "BTE.enabledColumns"
    private static let locationPrecisionKey = "BTE.locationPrecision"

    private static func loadLocationPrecision() -> LocationPrecision {
        let raw = UserDefaults.standard.string(forKey: locationPrecisionKey) ?? ""
        return LocationPrecision(rawValue: raw) ?? .decimal
    }

    private static func loadEnabledColumns() -> Set<CSVColumn> {
        guard let raw = UserDefaults.standard.string(forKey: enabledColumnsKey) else {
            return Set(CSVColumn.allCases)
        }
        let columns = raw
            .split(separator: ",")
            .compactMap { CSVColumn(rawValue: String($0)) }
        return columns.isEmpty ? Set(CSVColumn.allCases) : Set(columns)
    }
}

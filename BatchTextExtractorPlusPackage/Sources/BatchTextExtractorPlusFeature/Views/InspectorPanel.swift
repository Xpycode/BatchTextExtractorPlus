import SwiftUI

/// Right-side inspector pane: live CSV-row preview for the currently-selected item,
/// per-column include/exclude toggles, and a "Re-run for this image" action.
public struct InspectorPanel: View {
    @Bindable public var state: AppState

    public init(state: AppState) {
        self.state = state
    }

    public var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                previewSection
                Divider().overlay(Theme.separator)
                columnsSection
            }
        }
        .background(Theme.panelBackground)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            footer
        }
    }

    // MARK: - Preview section

    private var previewSection: some View {
        VStack(alignment: .leading, spacing: 0) {
            sectionHeader(title: "Preview", trailing: previewSubtitle)

            if state.orderedEnabledColumns.isEmpty {
                emptyHint("All columns disabled")
            } else if state.selectedRow == nil {
                emptyHint(state.region == nil
                          ? "Set a region and Run Batch to see preview"
                          : state.items.isEmpty
                            ? "Add images to get started"
                            : "Run Batch to see preview")
            } else {
                ForEach(state.orderedEnabledColumns) { column in
                    previewRow(column: column)
                    Divider().overlay(Theme.separator)
                }
            }
        }
    }

    private var previewSubtitle: String? {
        guard let item = state.representativeItem else { return nil }
        return item.displayName
    }

    private func previewRow(column: CSVColumn) -> some View {
        let precision = state.locationPrecision
        let value = state.selectedRow.map { column.previewValue(for: $0, locationPrecision: precision) } ?? ""
        return VStack(alignment: .leading, spacing: 2) {
            Text(column.displayName)
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(Theme.textMuted)
                .textCase(.uppercase)
            Text(value.isEmpty ? "—" : value)
                .font(.system(size: 12, design: column.previewMonospaced ? .monospaced : .default))
                .foregroundStyle(value.isEmpty ? Theme.textDim : Theme.text)
                .textSelection(.enabled)
                .lineLimit(column == .ocrText ? 6 : 2)
                .truncationMode(.tail)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
    }

    // MARK: - Columns section

    private var columnsSection: some View {
        VStack(alignment: .leading, spacing: 0) {
            sectionHeader(
                title: "Columns",
                trailing: "\(state.enabledColumns.count) of \(CSVColumn.allCases.count)"
            )
            columnsMenu
                .padding(.horizontal, 12)
                .padding(.bottom, 10)
        }
    }

    private var columnsMenu: some View {
        Menu {
            ForEach(CSVColumn.allCases) { column in
                Toggle(column.displayName, isOn: Binding(
                    get: { state.enabledColumns.contains(column) },
                    set: { _ in state.toggleColumn(column) }
                ))
            }
            Divider()
            Picker("Location precision", selection: $state.locationPrecision) {
                ForEach(LocationPrecision.allCases) { precision in
                    Text("\(precision.displayName) — \(precision.sampleLatitude)")
                        .tag(precision)
                }
            }
            Divider()
            Button("Show All") {
                state.enabledColumns = Set(CSVColumn.allCases)
            }
        } label: {
            HStack(spacing: 6) {
                Image(systemName: "checklist")
                    .font(.system(size: 11))
                    .foregroundStyle(Theme.textMuted)
                Text("Choose Columns…")
                    .font(.system(size: 12))
                    .foregroundStyle(Theme.text)
                Spacer()
                Image(systemName: "chevron.up.chevron.down")
                    .font(.system(size: 9))
                    .foregroundStyle(Theme.textDim)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 6)
                    .fill(Theme.canvasBackground.opacity(0.5))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 6)
                    .stroke(Theme.separator, lineWidth: 0.5)
            )
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
    }

    // MARK: - Footer

    private var footer: some View {
        VStack(spacing: 0) {
            Divider().overlay(Theme.separator)
            HStack(spacing: 6) {
                if state.isProcessing {
                    ProgressView().controlSize(.mini)
                    Text("Working…")
                        .font(.system(size: 11))
                        .foregroundStyle(Theme.textMuted)
                } else {
                    Image(systemName: "arrow.clockwise")
                        .font(.system(size: 11))
                        .foregroundStyle(state.canRerunSelected ? Theme.text : Theme.textDim)
                    Button("Re-run for this image") {
                        Task { await state.rerunSelected() }
                    }
                    .buttonStyle(.plain)
                    .font(.system(size: 11))
                    .foregroundStyle(state.canRerunSelected ? Theme.textMuted : Theme.textDim)
                    .disabled(!state.canRerunSelected)
                }
                Spacer()
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity, minHeight: 16)
        }
        .background(Theme.panelBackground)
    }

    // MARK: - Helpers

    private func sectionHeader(title: String, trailing: String? = nil) -> some View {
        HStack {
            Text(title)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(Theme.textMuted)
                .textCase(.uppercase)
            Spacer()
            if let trailing {
                Text(trailing)
                    .font(.system(size: 11))
                    .foregroundStyle(Theme.textDim)
                    .lineLimit(1)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
    }

    private func emptyHint(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 12))
            .foregroundStyle(Theme.textDim)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 12)
            .padding(.vertical, 12)
    }
}

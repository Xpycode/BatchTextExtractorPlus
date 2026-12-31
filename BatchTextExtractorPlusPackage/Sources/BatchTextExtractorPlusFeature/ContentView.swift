import SwiftUI
import UniformTypeIdentifiers

public struct ContentView: View {
    @Bindable public var state: AppState
    @State private var isDropTargeted: Bool = false

    public init(state: AppState) {
        self.state = state
    }

    public var body: some View {
        VStack(spacing: 0) {
            HSplitView {
                sidebar
                canvas
                InspectorPanel(state: state)
                    .frame(minWidth: 220, idealWidth: 300, maxWidth: 500)
            }
            .layoutPriority(1)
        }
        .toolbar {
            ToolbarItemGroup(placement: .navigation) {
                Button {
                    state.addImageItems(ImageImporter.pick())
                } label: {
                    Label("Add", systemImage: "plus")
                }
                .buttonStyle(FCPToolbarButtonStyle())
                .help("Add images or folders")

                if !state.items.isEmpty {
                    Button(role: .destructive) {
                        state.clearBatch()
                    } label: {
                        Label("Clear", systemImage: "trash")
                    }
                    .buttonStyle(FCPToolbarButtonStyle())
                    .help("Remove all images from the batch")
                }
            }

            ToolbarItemGroup(placement: .primaryAction) {
                Button {
                    Task { await state.runBatch() }
                } label: {
                    if state.isProcessing {
                        ProgressView().controlSize(.small)
                    } else {
                        Label("Run Batch", systemImage: "play.fill")
                    }
                }
                .buttonStyle(FCPToolbarButtonStyle())
                .disabled(!state.canRun)
                .help("Run OCR on all images")

                Button {
                    state.exportCSV()
                } label: {
                    Label("Export CSV", systemImage: "square.and.arrow.up")
                }
                .buttonStyle(FCPToolbarButtonStyle())
                .disabled(!state.canExport)
                .help("Export results as CSV")
            }
        }
        .toolbarRole(.editor)
    }

    // MARK: - Sidebar

    private var sidebar: some View {
        VStack(alignment: .leading, spacing: 0) {
            sidebarHeader
            Divider().overlay(Theme.separator)

            if state.items.isEmpty {
                emptySidebar
            } else {
                List(selection: Binding(
                    get: { state.selectedItemID },
                    set: { state.selectedItemID = $0 }
                )) {
                    ForEach(state.items) { item in
                        sidebarRow(item: item)
                            .tag(item.id)
                    }
                }
                .scrollContentBackground(.hidden)
                .scrollIndicators(.visible)
                .background(Theme.sidebarBackground)
            }
            sidebarFooter
        }
        .frame(minWidth: 220, idealWidth: 280, maxWidth: 360)
        .background(Theme.sidebarBackground)
        .overlay {
            if isDropTargeted {
                RoundedRectangle(cornerRadius: 8)
                    .stroke(Theme.accent, lineWidth: 2)
                    .padding(2)
                    .allowsHitTesting(false)
            }
        }
        .onDrop(of: DropHandler.acceptedTypes, isTargeted: $isDropTargeted) { providers in
            handleDrop(providers: providers)
        }
    }

    private var sidebarHeader: some View {
        HStack {
            Text("Batch")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(Theme.textMuted)
                .textCase(.uppercase)
            Spacer()
            if !state.items.isEmpty {
                Text("\(state.items.count)")
                    .font(.system(size: 11))
                    .foregroundStyle(Theme.textDim)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
    }

    private var emptySidebar: some View {
        GeometryReader { geo in
            ZStack(alignment: .topLeading) {
                Color.clear
                RoundedRectangle(cornerRadius: 8)
                    .stroke(Theme.separator, style: StrokeStyle(lineWidth: 1, dash: [4, 4]))
                    .frame(
                        width: max(0, geo.size.width - 24),
                        height: max(0, geo.size.height - 12)
                    )
                    .offset(x: 12, y: 12)
                VStack(spacing: 8) {
                    Image(systemName: "square.and.arrow.down")
                        .font(.system(size: 22, weight: .light))
                        .foregroundStyle(Theme.textDim)
                    Text("Drop images here")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(Theme.textMuted)
                    Text("or press ⌘O")
                        .font(.system(size: 11))
                        .foregroundStyle(Theme.textDim)
                }
                .frame(width: geo.size.width, height: geo.size.height)
            }
        }
    }

    private func sidebarRow(item: ImageItem) -> some View {
        let outcome = state.rows.first(where: { $0.item == item })?.outcome
        return HStack(spacing: 8) {
            statusDot(outcome: outcome)
            Text(item.displayName)
                .font(.system(size: 12))
                .foregroundStyle(Theme.text)
                .lineLimit(1)
                .truncationMode(.middle)
            Spacer()
        }
        .padding(.vertical, 2)
    }

    @ViewBuilder
    private func statusDot(outcome: BatchRow.Outcome?) -> some View {
        switch outcome {
        case .success: Circle().fill(Color.green).frame(width: 7, height: 7)
        case .failure: Circle().fill(Color.red).frame(width: 7, height: 7)
        case .none:    Circle().fill(Theme.textDim).frame(width: 7, height: 7)
        }
    }

    /// Sidebar bottom strip — shows batch progress + Cancel when a run is in flight,
    /// otherwise an empty strip of the same height so the three pane footers align.
    private var sidebarFooter: some View {
        VStack(spacing: 0) {
            Divider().overlay(Theme.separator)
            Group {
                if state.isProcessing {
                    progressFooterContent
                } else {
                    Color.clear.frame(height: 16)
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity)
        }
        .background(Theme.sidebarBackground)
    }

    private var progressFooterContent: some View {
        let total = max(state.progressTotal, 1)
        let fraction = Double(state.progressDone) / Double(total)
        return VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 6) {
                Text("\(state.progressDone) of \(state.progressTotal)")
                    .font(.system(size: 11).monospacedDigit())
                    .foregroundStyle(Theme.textMuted)
                Spacer()
                Text("\(Int((fraction * 100).rounded()))%")
                    .font(.system(size: 11).monospacedDigit())
                    .foregroundStyle(Theme.textDim)
                Button("Cancel") { state.cancelBatch() }
                    .buttonStyle(.plain)
                    .font(.system(size: 11))
                    .foregroundStyle(Theme.textMuted)
            }
            ProgressView(value: fraction)
                .progressViewStyle(.linear)
                .tint(.accentColor)
        }
    }

    // MARK: - Canvas

    private var canvas: some View {
        ZStack {
            Theme.canvasBackground
            if let item = state.representativeItem {
                RegionEditorView(
                    imageURL: item.url,
                    region: Binding(
                        get: { state.region },
                        set: { state.region = $0 }
                    )
                )
                .padding(16)
            } else {
                emptyCanvas
            }
        }
        .frame(minWidth: 480)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            canvasFooter
        }
        .overlay {
            if isDropTargeted {
                RoundedRectangle(cornerRadius: 8)
                    .stroke(Theme.accent, lineWidth: 2)
                    .padding(2)
                    .allowsHitTesting(false)
            }
        }
        .onDrop(of: DropHandler.acceptedTypes, isTargeted: $isDropTargeted) { providers in
            handleDrop(providers: providers)
        }
    }

    /// Canvas bottom strip — region status + Clear button. The region is drawn on the
    /// canvas, so its status indicator belongs here. Errors surface here too.
    private var canvasFooter: some View {
        VStack(spacing: 0) {
            Divider().overlay(Theme.separator)
            HStack(spacing: 6) {
                Image(systemName: state.region == nil ? "rectangle.dashed" : "checkmark.rectangle")
                    .font(.system(size: 11))
                    .foregroundStyle(state.region == nil ? Theme.textDim : Theme.text)
                Text(state.region == nil ? "No region" : "Region set")
                    .font(.system(size: 11))
                    .foregroundStyle(Theme.textMuted)
                Spacer()
                if let err = state.lastError {
                    Text(err)
                        .font(.system(size: 11))
                        .foregroundStyle(.red)
                        .lineLimit(1)
                        .truncationMode(.tail)
                }
                if state.region != nil {
                    Button("Clear") { state.clearRegion() }
                        .buttonStyle(.plain)
                        .font(.system(size: 11))
                        .foregroundStyle(Theme.textMuted)
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity, minHeight: 16)
        }
        .background(Theme.canvasBackground)
    }

    private func handleDrop(providers: [NSItemProvider]) -> Bool {
        let box = ProvidersBox(providers)
        Task.detached {
            let items = await DropHandler.resolve(providers: box.providers)
            if !items.isEmpty {
                await MainActor.run { state.addImageItems(items) }
            }
        }
        return true
    }

    private var emptyCanvas: some View {
        Image(systemName: "photo.on.rectangle.angled")
            .font(.system(size: 56, weight: .ultraLight))
            .foregroundStyle(Theme.textDim.opacity(0.5))
    }
}

/// Sendable shim mirroring DropHandler's internal ProviderBox — NSItemProvider
/// is thread-safe at runtime but not formally Sendable in the SDK.
private struct ProvidersBox: @unchecked Sendable {
    let providers: [NSItemProvider]
    init(_ providers: [NSItemProvider]) { self.providers = providers }
}

#Preview {
    ContentView(state: AppState())
        .preferredColorScheme(.dark)
        .frame(width: 1000, height: 600)
}

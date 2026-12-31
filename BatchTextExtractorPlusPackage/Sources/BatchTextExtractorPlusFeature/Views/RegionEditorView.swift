import AppKit
import SwiftUI

/// Phase-1 region editor: shows a representative image fitted into the canvas and lets the
/// user drag to draw / move a single rectangle. The rectangle is stored in normalized
/// SwiftUI coordinates (origin top-left, 0...1) on `region`.
///
/// The image and editor share the same frame so that drag-gesture .local coordinates
/// map directly to image-display coordinates — no letterbox-offset math anywhere.
public struct RegionEditorView: View {

    public let imageURL: URL
    @Binding public var region: RegionRect?

    @State private var nsImage: NSImage?
    @State private var gesture: GestureState = .idle

    private let minimumNormalized: CGFloat = 0.02

    public init(imageURL: URL, region: Binding<RegionRect?>) {
        self.imageURL = imageURL
        self._region = region
    }

    public var body: some View {
        GeometryReader { geo in
            content(in: geo.size)
                .frame(width: geo.size.width, height: geo.size.height)
        }
        .task(id: imageURL) {
            nsImage = NSImage(contentsOf: imageURL)
            gesture = .idle
        }
    }

    @ViewBuilder
    private func content(in container: CGSize) -> some View {
        if let nsImage {
            let displaySize = aspectFit(image: nsImage.size, in: container)

            ZStack {
                Image(nsImage: nsImage)
                    .resizable()
                    .interpolation(.high)

                editorOverlay(displaySize: displaySize)
            }
            .frame(width: displaySize.width, height: displaySize.height)
        } else {
            ProgressView().controlSize(.small)
        }
    }

    // MARK: - Editor overlay (shares frame with image)

    @ViewBuilder
    private func editorOverlay(displaySize: CGSize) -> some View {
        ZStack {
            // Gesture surface fills the editor frame
            Rectangle()
                .fill(Color.clear)
                .contentShape(Rectangle())
                .gesture(primaryGesture(displaySize: displaySize))

            // Existing region: dim-outside + selection border
            if let displayRect = displayRect(in: displaySize) {
                dimmingOverlay(regionRect: displayRect, in: displaySize)
                Rectangle()
                    .stroke(Color.accentColor, lineWidth: 2)
                    .frame(width: displayRect.width, height: displayRect.height)
                    .position(x: displayRect.midX, y: displayRect.midY)
                    .allowsHitTesting(false)
            }

            // Live drawing preview
            if case .drawing(let start, let current) = gesture {
                let preview = clampedRect(start: start, current: current, in: displaySize)
                Rectangle()
                    .fill(Color.accentColor.opacity(0.18))
                    .overlay(
                        Rectangle()
                            .strokeBorder(Color.accentColor, style: StrokeStyle(lineWidth: 2, dash: [6, 3]))
                    )
                    .frame(width: preview.width, height: preview.height)
                    .position(x: preview.midX, y: preview.midY)
                    .allowsHitTesting(false)
            }
        }
    }

    // MARK: - Gestures

    /// Single drag-gesture that decides "draw new" vs "move existing" based on the
    /// pointer's start location relative to any existing region.
    private func primaryGesture(displaySize: CGSize) -> some Gesture {
        DragGesture(minimumDistance: 4, coordinateSpace: .local)
            .onChanged { value in
                switch gesture {
                case .idle:
                    if let existing = displayRect(in: displaySize),
                       existing.contains(value.startLocation) {
                        gesture = .moving(startRect: region ?? RegionRect(.zero), startLocation: value.startLocation)
                    } else {
                        gesture = .drawing(start: value.startLocation, current: value.location)
                    }

                case .drawing(let start, _):
                    gesture = .drawing(start: start, current: value.location)

                case .moving(let startRect, let startLocation):
                    let dx = (value.location.x - startLocation.x) / displaySize.width
                    let dy = (value.location.y - startLocation.y) / displaySize.height
                    var candidate = startRect
                    candidate.x += dx
                    candidate.y += dy
                    region = clampNormalized(candidate)
                }
            }
            .onEnded { value in
                defer { gesture = .idle }
                switch gesture {
                case .drawing(let start, _):
                    let r = clampedRect(start: start, current: value.location, in: displaySize)
                    let normalized = CGRect(
                        x: r.minX / displaySize.width,
                        y: r.minY / displaySize.height,
                        width: r.width / displaySize.width,
                        height: r.height / displaySize.height
                    )
                    guard normalized.width >= minimumNormalized,
                          normalized.height >= minimumNormalized else { return }
                    region = RegionRect(normalized)

                case .moving, .idle:
                    break
                }
            }
    }

    // MARK: - Geometry helpers

    private func displayRect(in displaySize: CGSize) -> CGRect? {
        guard let region else { return nil }
        return region.pixelRect(in: displaySize)
    }

    private func clampedRect(start: CGPoint, current: CGPoint, in size: CGSize) -> CGRect {
        let minX = max(0, min(start.x, current.x))
        let minY = max(0, min(start.y, current.y))
        let maxX = min(size.width, max(start.x, current.x))
        let maxY = min(size.height, max(start.y, current.y))
        return CGRect(x: minX, y: minY,
                      width: max(0, maxX - minX),
                      height: max(0, maxY - minY))
    }

    private func clampNormalized(_ rect: RegionRect) -> RegionRect {
        var r = rect
        r.x = max(0, min(r.x, 1 - r.width))
        r.y = max(0, min(r.y, 1 - r.height))
        return r
    }

    @ViewBuilder
    private func dimmingOverlay(regionRect rect: CGRect, in size: CGSize) -> some View {
        let dim = Color.black.opacity(0.45)
        if rect.minY > 0 {
            Rectangle().fill(dim)
                .frame(width: size.width, height: rect.minY)
                .position(x: size.width / 2, y: rect.minY / 2)
                .allowsHitTesting(false)
        }
        if rect.maxY < size.height {
            let h = size.height - rect.maxY
            Rectangle().fill(dim)
                .frame(width: size.width, height: h)
                .position(x: size.width / 2, y: rect.maxY + h / 2)
                .allowsHitTesting(false)
        }
        if rect.minX > 0 {
            Rectangle().fill(dim)
                .frame(width: rect.minX, height: rect.height)
                .position(x: rect.minX / 2, y: rect.midY)
                .allowsHitTesting(false)
        }
        if rect.maxX < size.width {
            let w = size.width - rect.maxX
            Rectangle().fill(dim)
                .frame(width: w, height: rect.height)
                .position(x: rect.maxX + w / 2, y: rect.midY)
                .allowsHitTesting(false)
        }
    }

    private func aspectFit(image: CGSize, in container: CGSize) -> CGSize {
        guard image.width > 0, image.height > 0,
              container.width > 0, container.height > 0 else { return .zero }
        let scale = min(container.width / image.width, container.height / image.height)
        return CGSize(width: image.width * scale, height: image.height * scale)
    }

    // MARK: - Gesture state

    private enum GestureState: Equatable {
        case idle
        case drawing(start: CGPoint, current: CGPoint)
        case moving(startRect: RegionRect, startLocation: CGPoint)
    }
}

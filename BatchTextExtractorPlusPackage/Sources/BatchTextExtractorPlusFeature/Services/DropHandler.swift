import AppKit
import Foundation
import UniformTypeIdentifiers

/// Bridges SwiftUI `.onDrop` NSItemProviders to ImageItems, accepting files and
/// folders (folders walked non-recursively via ImageImporter.expand).
public enum DropHandler {

    /// UTTypes a SwiftUI `.onDrop(of:)` should advertise to accept image files or folders.
    public static let acceptedTypes: [UTType] = [.fileURL]

    /// Resolve a SwiftUI drop's NSItemProviders into deduped ImageItems in stable
    /// first-seen order. Per-provider failures are swallowed.
    public static func resolve(providers: [NSItemProvider]) async -> [ImageItem] {
        let boxes = providers.map(ProviderBox.init(_:))
        let urls = await withTaskGroup(of: URL?.self, returning: [URL].self) { group in
            for box in boxes {
                group.addTask { await loadFileURL(from: box.provider) }
            }
            var collected: [URL] = []
            collected.reserveCapacity(boxes.count)
            for await url in group where url != nil {
                collected.append(url!)
            }
            return collected
        }

        let items = urls.flatMap(ImageImporter.expand(_:))
        return ImageImporter.dedup(items)
    }

    private static func loadFileURL(from provider: NSItemProvider) async -> URL? {
        await withCheckedContinuation { continuation in
            _ = provider.loadDataRepresentation(for: .fileURL) { data, _ in
                guard let data,
                      let url = URL(dataRepresentation: data, relativeTo: nil)
                else {
                    continuation.resume(returning: nil)
                    return
                }
                continuation.resume(returning: url)
            }
        }
    }
}

/// Sendable shim for NSItemProvider, which is thread-safe at runtime but not
/// formally Sendable in the SDK as of macOS 14.
private struct ProviderBox: @unchecked Sendable {
    let provider: NSItemProvider
    init(_ provider: NSItemProvider) { self.provider = provider }
}

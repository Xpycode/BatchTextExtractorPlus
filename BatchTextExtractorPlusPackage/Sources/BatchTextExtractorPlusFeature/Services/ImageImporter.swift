import AppKit
import UniformTypeIdentifiers

/// Presents NSOpenPanel for picking image files or a folder of images.
/// Phase 1: non-recursive folder walk. HEIC / JPEG / PNG / TIFF.
@MainActor
public enum ImageImporter {

    public static let supportedTypes: [UTType] = [.heic, .jpeg, .png, .tiff]

    nonisolated public static let supportedExtensions: Set<String> = [
        "heic", "jpg", "jpeg", "png", "tif", "tiff",
    ]

    /// Show one NSOpenPanel that accepts files AND folders. Files are added directly;
    /// folders are walked non-recursively and their image children added.
    /// - Returns: deduped ImageItems, or empty if cancelled.
    public static func pick() -> [ImageItem] {
        let panel = NSOpenPanel()
        panel.title = "Add Images or Folders"
        panel.message = "Pick image files, folders, or any mix of both."
        panel.prompt = "Add"
        panel.allowsMultipleSelection = true
        panel.canChooseFiles = true
        panel.canChooseDirectories = true
        panel.allowedContentTypes = supportedTypes
        guard panel.runModal() == .OK else { return [] }
        return dedup(panel.urls.flatMap(expand(_:)))
    }

    /// If `url` is a folder, return its image children (non-recursive, hidden skipped).
    /// If it's a file, return it as a single-element array.
    nonisolated public static func expand(_ url: URL) -> [ImageItem] {
        let fm = FileManager.default
        var isDir: ObjCBool = false
        guard fm.fileExists(atPath: url.path, isDirectory: &isDir) else { return [] }

        if !isDir.boolValue {
            return [ImageItem(url: url)]
        }

        guard let children = try? fm.contentsOfDirectory(
            at: url,
            includingPropertiesForKeys: [.isRegularFileKey],
            options: [.skipsHiddenFiles, .skipsSubdirectoryDescendants]
        ) else { return [] }

        return children
            .filter { supportedExtensions.contains($0.pathExtension.lowercased()) }
            .map(ImageItem.init(url:))
    }

    /// Stable dedup by canonical path; preserves first-seen order.
    nonisolated public static func dedup(_ items: [ImageItem]) -> [ImageItem] {
        var seen = Set<String>()
        var out: [ImageItem] = []
        out.reserveCapacity(items.count)
        for item in items where seen.insert(item.canonicalPath).inserted {
            out.append(item)
        }
        return out
    }
}

import Foundation

/// An image file picked for the batch. Identity is the canonical resolved path so that
/// adding the same file twice through different routes (alias, ../, symlink) is deduped.
public struct ImageItem: Identifiable, Hashable, Sendable {
    public let id: UUID
    public let url: URL
    public let canonicalPath: String
    public let displayName: String

    public init(url: URL) {
        self.id = UUID()
        self.url = url
        self.canonicalPath = url.standardizedFileURL.resolvingSymlinksInPath().path
        self.displayName = url.lastPathComponent
    }

    public static func == (lhs: ImageItem, rhs: ImageItem) -> Bool {
        lhs.canonicalPath == rhs.canonicalPath
    }

    public func hash(into hasher: inout Hasher) {
        hasher.combine(canonicalPath)
    }
}

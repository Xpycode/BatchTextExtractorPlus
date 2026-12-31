import CoreGraphics

/// A rectangular region stored in normalized SwiftUI coordinates (origin top-left, 0...1).
///
/// Phase 1: a single global region that is applied to every image in the batch.
/// Storing in normalized coords lets the same region travel across images of different sizes.
public struct RegionRect: Equatable, Hashable, Sendable, Codable {
    public var x: CGFloat
    public var y: CGFloat
    public var width: CGFloat
    public var height: CGFloat

    public init(x: CGFloat, y: CGFloat, width: CGFloat, height: CGFloat) {
        self.x = x
        self.y = y
        self.width = width
        self.height = height
    }

    public init(_ rect: CGRect) {
        self.init(x: rect.origin.x, y: rect.origin.y, width: rect.size.width, height: rect.size.height)
    }

    public var cgRect: CGRect {
        CGRect(x: x, y: y, width: width, height: height)
    }

    /// Region in Vision's normalized coordinate system (origin bottom-left).
    /// Use as `VNRecognizeTextRequest.regionOfInterest`.
    public var visionRegionOfInterest: CGRect {
        CGRect(x: x, y: 1.0 - y - height, width: width, height: height)
    }

    /// Region in pixel coordinates with origin top-left, given the image's pixel size.
    public func pixelRect(in imageSize: CGSize) -> CGRect {
        CGRect(
            x: x * imageSize.width,
            y: y * imageSize.height,
            width: width * imageSize.width,
            height: height * imageSize.height
        )
    }
}

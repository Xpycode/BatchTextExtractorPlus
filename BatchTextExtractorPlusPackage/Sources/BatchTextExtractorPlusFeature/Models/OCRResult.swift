import CoreGraphics
import Foundation

/// Result of running OCR + metadata extraction on one image.
/// `latitude` / `longitude` are signed decimal degrees (positive = N/E, negative = S/W).
public struct OCRResult: Sendable {
    public let text: String
    public let confidence: Float
    public let imageSize: CGSize
    public let regionPixelRect: CGRect
    public let creationDate: Date?
    public let modificationDate: Date?
    public let exifDateTimeOriginal: Date?
    public let latitude: Double?
    public let longitude: Double?
    public let altitude: Double?

    public init(
        text: String,
        confidence: Float,
        imageSize: CGSize,
        regionPixelRect: CGRect,
        creationDate: Date?,
        modificationDate: Date?,
        exifDateTimeOriginal: Date?,
        latitude: Double? = nil,
        longitude: Double? = nil,
        altitude: Double? = nil
    ) {
        self.text = text
        self.confidence = confidence
        self.imageSize = imageSize
        self.regionPixelRect = regionPixelRect
        self.creationDate = creationDate
        self.modificationDate = modificationDate
        self.exifDateTimeOriginal = exifDateTimeOriginal
        self.latitude = latitude
        self.longitude = longitude
        self.altitude = altitude
    }
}

/// One row in the output CSV: an ImageItem paired with either its OCRResult or the error
/// that prevented OCR. Phase-1 vertical slice writes a single one of these to disk.
public struct BatchRow: Sendable {
    public let item: ImageItem
    public let region: RegionRect
    public let outcome: Outcome

    public enum Outcome: Sendable {
        case success(OCRResult)
        case failure(String)
    }

    public init(item: ImageItem, region: RegionRect, outcome: Outcome) {
        self.item = item
        self.region = region
        self.outcome = outcome
    }
}

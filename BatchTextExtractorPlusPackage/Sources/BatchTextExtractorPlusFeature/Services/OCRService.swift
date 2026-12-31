import CoreGraphics
import Foundation
import ImageIO
import Vision

public enum OCRError: Error, Sendable {
    case imageLoadFailed(URL)
    case recognitionFailed(String)
}

/// Loads an image from disk, runs Vision text recognition restricted to a normalized
/// region, and reads file & EXIF metadata. Sendable so it can be used across actors.
public final class OCRService: Sendable {

    private let recognitionLanguages: [String]
    private let recognitionLevel: VNRequestTextRecognitionLevel
    private let usesLanguageCorrection: Bool

    public init(
        recognitionLanguages: [String] = ["en-US"],
        recognitionLevel: VNRequestTextRecognitionLevel = .accurate,
        usesLanguageCorrection: Bool = true
    ) {
        self.recognitionLanguages = recognitionLanguages
        self.recognitionLevel = recognitionLevel
        self.usesLanguageCorrection = usesLanguageCorrection
    }

    /// OCR the given image URL, scoped to `region`. Returns combined text + average
    /// confidence + image size in pixels + parsed metadata.
    public func process(url: URL, region: RegionRect) async throws -> OCRResult {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              let cgImage = CGImageSourceCreateImageAtIndex(source, 0, nil) else {
            throw OCRError.imageLoadFailed(url)
        }
        let imageSize = CGSize(width: cgImage.width, height: cgImage.height)
        let exifDate = extractExifDateTimeOriginal(from: source)
        let gps = extractGPS(from: source)
        let (creation, modification) = readFileDates(at: url)

        let (text, confidence) = try await recognize(
            cgImage: cgImage,
            visionRegion: region.visionRegionOfInterest
        )

        return OCRResult(
            text: text,
            confidence: confidence,
            imageSize: imageSize,
            regionPixelRect: region.pixelRect(in: imageSize),
            creationDate: creation,
            modificationDate: modification,
            exifDateTimeOriginal: exifDate,
            latitude: gps.latitude,
            longitude: gps.longitude,
            altitude: gps.altitude
        )
    }

    // MARK: - Vision

    private func recognize(
        cgImage: CGImage,
        visionRegion: CGRect
    ) async throws -> (String, Float) {
        let languages = self.recognitionLanguages
        let level = self.recognitionLevel
        let useCorrection = self.usesLanguageCorrection

        return try await withCheckedThrowingContinuation { continuation in
            let request = VNRecognizeTextRequest { request, error in
                if let error {
                    continuation.resume(throwing: OCRError.recognitionFailed(error.localizedDescription))
                    return
                }
                let observations = (request.results as? [VNRecognizedTextObservation]) ?? []
                var lines: [String] = []
                var totalConfidence: Float = 0
                var count = 0
                for obs in observations {
                    guard let top = obs.topCandidates(1).first else { continue }
                    lines.append(top.string)
                    totalConfidence += top.confidence
                    count += 1
                }
                let text = lines.joined(separator: "\n")
                let avg = count > 0 ? totalConfidence / Float(count) : 0
                continuation.resume(returning: (text, avg))
            }
            request.recognitionLevel = level
            request.usesLanguageCorrection = useCorrection
            request.recognitionLanguages = languages
            request.regionOfInterest = visionRegion

            let handler = VNImageRequestHandler(cgImage: cgImage, options: [:])
            do {
                try handler.perform([request])
            } catch {
                continuation.resume(throwing: OCRError.recognitionFailed(error.localizedDescription))
            }
        }
    }

    // MARK: - Metadata

    private func extractExifDateTimeOriginal(from source: CGImageSource) -> Date? {
        guard let props = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let exif = props[kCGImagePropertyExifDictionary] as? [CFString: Any],
              let dateString = exif[kCGImagePropertyExifDateTimeOriginal] as? String else {
            return nil
        }
        return try? Self.exifStrategy.parse(dateString)
    }

    private func readFileDates(at url: URL) -> (created: Date?, modified: Date?) {
        let values = try? url.resourceValues(forKeys: [.creationDateKey, .contentModificationDateKey])
        return (values?.creationDate, values?.contentModificationDate)
    }

    /// EXIF GPS dictionary returns latitude/longitude as POSITIVE decimal degrees with a
    /// separate hemisphere ref ("N"/"S", "E"/"W"). We convert to signed decimal so a single
    /// Double carries hemisphere via its sign — N/E positive, S/W negative.
    private func extractGPS(from source: CGImageSource) -> (latitude: Double?, longitude: Double?, altitude: Double?) {
        guard let props = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let gps = props[kCGImagePropertyGPSDictionary] as? [CFString: Any] else {
            return (nil, nil, nil)
        }

        let lat: Double? = {
            guard let v = gps[kCGImagePropertyGPSLatitude] as? Double else { return nil }
            let ref = gps[kCGImagePropertyGPSLatitudeRef] as? String ?? "N"
            return ref.uppercased() == "S" ? -v : v
        }()

        let lon: Double? = {
            guard let v = gps[kCGImagePropertyGPSLongitude] as? Double else { return nil }
            let ref = gps[kCGImagePropertyGPSLongitudeRef] as? String ?? "E"
            return ref.uppercased() == "W" ? -v : v
        }()

        let alt: Double? = {
            guard let v = gps[kCGImagePropertyGPSAltitude] as? Double else { return nil }
            // GPSAltitudeRef: 0 = above sea level, 1 = below sea level.
            let ref = gps[kCGImagePropertyGPSAltitudeRef] as? Int ?? 0
            return ref == 1 ? -v : v
        }()

        return (lat, lon, alt)
    }

    /// EXIF DateTimeOriginal: "YYYY:MM:DD HH:MM:SS" (note colon date separators — not ISO8601).
    private static let exifStrategy = Date.ParseStrategy(
        format: "\(year: .defaultDigits):\(month: .twoDigits):\(day: .twoDigits) \(hour: .twoDigits(clock: .twentyFourHour, hourCycle: .zeroBased)):\(minute: .twoDigits):\(second: .twoDigits)",
        locale: Locale(identifier: "en_US_POSIX"),
        timeZone: TimeZone(secondsFromGMT: 0) ?? .gmt
    )
}

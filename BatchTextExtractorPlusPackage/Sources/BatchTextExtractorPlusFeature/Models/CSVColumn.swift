import Foundation

/// How latitude / longitude values are formatted in the inspector preview and CSV export.
/// Decimal preserves full precision (machine-friendly); the others progressively obfuscate
/// real location for sharing-safe exports.
public enum LocationPrecision: String, CaseIterable, Codable, Sendable, Identifiable {
    case decimal
    case dms
    case minute
    case degree

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .decimal: return "Decimal degrees"
        case .dms:     return "DMS (full)"
        case .minute:  return "Round to minute"
        case .degree:  return "Round to degree"
        }
    }

    public var sampleLatitude: String {
        switch self {
        case .decimal: return "54.20167"
        case .dms:     return #"54°12'06"N"#
        case .minute:  return "54°12'N"
        case .degree:  return "54°N"
        }
    }
}

/// Single source of truth for the export schema. Every column knows its CSV header,
/// its display name in the inspector, and how to extract its value from a `BatchRow`.
public enum CSVColumn: String, CaseIterable, Codable, Sendable, Identifiable {
    case filename
    case fullPath           = "full_path"
    case creationDate       = "creation_date"
    case modificationDate   = "modification_date"
    case ocrText            = "ocr_text"
    case ocrConfidence      = "ocr_confidence"
    case imageWidth         = "image_width"
    case imageHeight        = "image_height"
    case regionX            = "region_x"
    case regionY            = "region_y"
    case regionW            = "region_w"
    case regionH            = "region_h"
    case exifDateTimeOriginal = "exif_DateTimeOriginal"
    case latitude           = "latitude"
    case longitude          = "longitude"
    case altitude           = "altitude_m"

    public var id: String { rawValue }
    public var header: String { rawValue }

    public var displayName: String {
        switch self {
        case .filename:             return "Filename"
        case .fullPath:             return "Full Path"
        case .creationDate:         return "Creation Date"
        case .modificationDate:     return "Modification Date"
        case .ocrText:              return "OCR Text"
        case .ocrConfidence:        return "OCR Confidence"
        case .imageWidth:           return "Image Width"
        case .imageHeight:          return "Image Height"
        case .regionX:              return "Region X"
        case .regionY:              return "Region Y"
        case .regionW:              return "Region W"
        case .regionH:              return "Region H"
        case .exifDateTimeOriginal: return "EXIF DateTimeOriginal"
        case .latitude:             return "Latitude"
        case .longitude:            return "Longitude"
        case .altitude:             return "Altitude (m)"
        }
    }

    /// Extract the column's value as a CSV-ready string from a row.
    /// Empty string when the row has no OCRResult (failure case) and the column needs one.
    public func value(for row: BatchRow, locationPrecision: LocationPrecision = .decimal) -> String {
        let region = row.region
        let item = row.item

        switch row.outcome {
        case .success(let r):
            switch self {
            case .filename:             return item.displayName
            case .fullPath:             return item.url.path
            case .creationDate:         return Self.iso(r.creationDate)
            case .modificationDate:     return Self.iso(r.modificationDate)
            case .ocrText:              return r.text
            case .ocrConfidence:        return String(format: "%.4f", r.confidence)
            case .imageWidth:           return String(Int(r.imageSize.width.rounded()))
            case .imageHeight:          return String(Int(r.imageSize.height.rounded()))
            case .regionX:              return String(format: "%.6f", region.x)
            case .regionY:              return String(format: "%.6f", region.y)
            case .regionW:              return String(format: "%.6f", region.width)
            case .regionH:              return String(format: "%.6f", region.height)
            case .exifDateTimeOriginal: return Self.iso(r.exifDateTimeOriginal)
            case .latitude:             return Self.formatCoordinate(r.latitude, isLatitude: true, precision: locationPrecision)
            case .longitude:            return Self.formatCoordinate(r.longitude, isLatitude: false, precision: locationPrecision)
            case .altitude:             return Self.formatAltitude(r.altitude)
            }

        case .failure(let message):
            switch self {
            case .filename:             return item.displayName
            case .fullPath:             return item.url.path
            case .ocrText:              return "ERROR: " + message
            case .regionX:              return String(format: "%.6f", region.x)
            case .regionY:              return String(format: "%.6f", region.y)
            case .regionW:              return String(format: "%.6f", region.width)
            case .regionH:              return String(format: "%.6f", region.height)
            default:                    return ""
            }
        }
    }

    /// Inspector-preview-friendly value. Dates are humanized; everything else matches CSV.
    public func previewValue(for row: BatchRow, locationPrecision: LocationPrecision = .decimal) -> String {
        switch self {
        case .creationDate, .modificationDate, .exifDateTimeOriginal:
            let date: Date? = {
                guard case .success(let r) = row.outcome else { return nil }
                switch self {
                case .creationDate:         return r.creationDate
                case .modificationDate:     return r.modificationDate
                case .exifDateTimeOriginal: return r.exifDateTimeOriginal
                default:                    return nil
                }
            }()
            guard let date else { return "" }
            return date.formatted(date: .abbreviated, time: .shortened)
        default:
            return value(for: row, locationPrecision: locationPrecision)
        }
    }

    /// Whether the inspector preview should render this column's value in a monospaced font.
    /// True for numeric data (counts, coords, confidence); false for prose/dates/paths/names.
    public var previewMonospaced: Bool {
        switch self {
        case .ocrConfidence, .imageWidth, .imageHeight,
             .regionX, .regionY, .regionW, .regionH,
             .latitude, .longitude, .altitude:
            return true
        default:
            return false
        }
    }

    private static func iso(_ date: Date?) -> String {
        guard let date else { return "" }
        return date.formatted(.iso8601)
    }

    /// Format a signed decimal coordinate (positive = N/E, negative = S/W) for human display.
    /// `.decimal` preserves the sign and full precision; the other three convert to DMS-ish
    /// strings with an N/S/E/W hemisphere letter and progressively obfuscate.
    static func formatCoordinate(_ value: Double?, isLatitude: Bool, precision: LocationPrecision) -> String {
        guard let value else { return "" }

        if precision == .decimal {
            return String(format: "%.6f", value)
        }

        let hemisphere: String = isLatitude
            ? (value >= 0 ? "N" : "S")
            : (value >= 0 ? "E" : "W")

        let absValue = abs(value)
        let degrees = Int(absValue)
        let minutesDecimal = (absValue - Double(degrees)) * 60
        let minutes = Int(minutesDecimal)
        let seconds = Int((minutesDecimal - Double(minutes)) * 60)

        switch precision {
        case .decimal:
            return String(format: "%.6f", value)  // unreachable — handled above
        case .dms:
            return String(format: "%d°%02d'%02d\"%@", degrees, minutes, seconds, hemisphere)
        case .minute:
            return String(format: "%d°%02d'%@", degrees, minutes, hemisphere)
        case .degree:
            return String(format: "%d°%@", degrees, hemisphere)
        }
    }

    static func formatAltitude(_ value: Double?) -> String {
        guard let value else { return "" }
        return String(format: "%.1f", value)
    }
}

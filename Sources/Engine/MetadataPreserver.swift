import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

enum ExportFormat: String, CaseIterable, Identifiable, Sendable {
    case heic
    case jpeg
    case png

    var id: String { rawValue }

    var title: String {
        switch self {
        case .heic:
            return "HEIC (Tiết kiệm dung lượng)"
        case .jpeg:
            return "JPEG (Tương thích cao)"
        case .png:
            return "PNG (Giữ nền trong suốt)"
        }
    }

    var fileExtension: String {
        switch self {
        case .heic:
            return "heic"
        case .jpeg:
            return "jpg"
        case .png:
            return "png"
        }
    }

    var utType: CFString {
        switch self {
        case .heic:
            return UTType.heic.identifier as CFString
        case .jpeg:
            return UTType.jpeg.identifier as CFString
        case .png:
            return UTType.png.identifier as CFString
        }
    }
}

enum MetadataPreserver {
    static func extractMetadata(from data: Data) -> [CFString: Any]? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let rawProperties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any] else {
            return nil
        }
        return rawProperties
    }

    /// Đặt lại hướng ảnh về chuẩn upright (1) sau khi pixel đã được xoay đúng, đồng thời giữ nguyên EXIF và GPS.
    static func sanitizedMetadata(from metadata: [CFString: Any]?) -> [CFString: Any] {
        var result: [CFString: Any] = metadata ?? [:]
        result[kCGImagePropertyOrientation] = 1

        if var tiff = result[kCGImagePropertyTIFFDictionary] as? [CFString: Any] {
            tiff[kCGImagePropertyTIFFOrientation] = 1
            result[kCGImagePropertyTIFFDictionary] = tiff
        }
        return result
    }

    static func encodeImage(
        _ cgImage: CGImage,
        metadata: [CFString: Any]?,
        format: ExportFormat,
        quality: Double
    ) -> (data: Data, actualFormat: ExportFormat)? {
        let clampedQuality = min(max(quality, 0.1), 1.0)
        var properties = sanitizedMetadata(from: metadata)
        if format != .png {
            properties[kCGImageDestinationLossyCompressionQuality] = clampedQuality
        }

        if let encoded = writeDestination(cgImage: cgImage, utType: format.utType, properties: properties) {
            return (encoded, format)
        }

        // Một số môi trường (ví dụ Simulator không hỗ trợ phần cứng HEIC) cần fallback sang JPEG.
        if format == .heic,
           let fallback = writeDestination(cgImage: cgImage, utType: ExportFormat.jpeg.utType, properties: properties) {
            return (fallback, .jpeg)
        }

        return nil
    }

    private static func writeDestination(
        cgImage: CGImage,
        utType: CFString,
        properties: [CFString: Any]
    ) -> Data? {
        let mutableData = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(mutableData, utType, 1, nil) else {
            return nil
        }
        CGImageDestinationAddImage(destination, cgImage, properties as CFDictionary)
        guard CGImageDestinationFinalize(destination) else {
            return nil
        }
        return mutableData as Data
    }
}

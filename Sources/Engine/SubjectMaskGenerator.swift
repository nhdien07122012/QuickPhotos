import CoreImage
import Foundation
import Vision

enum SubjectMaskError: LocalizedError {
    case noSubjectDetected
    case failedToGenerateMask

    var errorDescription: String? {
        switch self {
        case .noSubjectDetected:
            return "Không nhận diện được chủ thể nổi bật trong bức ảnh này."
        case .failedToGenerateMask:
            return "Không thể tạo mặt nạ tách chủ thể."
        }
    }
}

enum SubjectMaskGenerator {
    static func generateMask(for ciImage: CIImage) throws -> CIImage {
        let request = VNGenerateForegroundInstanceMaskRequest()
        let handler = VNImageRequestHandler(ciImage: ciImage, options: [:])
        try handler.perform([request])

        guard let result = request.results?.first, !result.allInstances.isEmpty else {
            throw SubjectMaskError.noSubjectDetected
        }

        let pixelBuffer = try result.generateScaledMaskForImage(
            forInstances: result.allInstances,
            from: handler
        )
        var maskImage = CIImage(cvPixelBuffer: pixelBuffer)

        let targetExtent = ciImage.extent
        if !maskImage.extent.isEmpty && !targetExtent.isEmpty {
            let scaleX = targetExtent.width / maskImage.extent.width
            let scaleY = targetExtent.height / maskImage.extent.height
            maskImage = maskImage.transformed(
                by: CGAffineTransform(translationX: -maskImage.extent.origin.x, y: -maskImage.extent.origin.y)
                    .scaledBy(x: scaleX, y: scaleY)
                    .translatedBy(x: targetExtent.origin.x, y: targetExtent.origin.y)
            )
            .cropped(to: targetExtent)
        }

        guard !maskImage.extent.isEmpty else {
            throw SubjectMaskError.failedToGenerateMask
        }
        return maskImage
    }
}

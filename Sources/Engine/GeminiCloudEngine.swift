import CoreImage
import Foundation
import UIKit

enum GeminiImageModel: String, CaseIterable, Identifiable, Codable, Sendable {
    case flash31 = "gemini-3.1-flash-image-preview"
    case pro3 = "gemini-3-pro-image-preview"
    case flash25 = "gemini-2.5-flash-image"

    var id: String { rawValue }

    var title: String {
        switch self {
        case .flash31: return "Gemini 3.1 Flash Image (Khuyên dùng)"
        case .pro3: return "Gemini 3 Pro Image (Chất lượng cao)"
        case .flash25: return "Gemini 2.5 Flash Image (Ổn định)"
        }
    }

    var shortTitle: String {
        switch self {
        case .flash31: return "Gemini 3.1 Flash"
        case .pro3: return "Gemini 3 Pro"
        case .flash25: return "Gemini 2.5 Flash"
        }
    }

    var subtitle: String {
        switch self {
        case .flash31: return "Thế hệ mới, làm nét toàn ảnh nhanh và sắc nét"
        case .pro3: return "Tái tạo chi tiết tối đa cho ảnh mờ nặng"
        case .flash25: return "Xử lý nhanh, tiết kiệm hạn mức API"
        }
    }

    var supportsImageSize: Bool {
        switch self {
        case .flash31, .pro3: return true
        case .flash25: return false
        }
    }
}

enum GeminiImageSize: String, CaseIterable, Identifiable, Codable, Sendable {
    case k1 = "1K"
    case k2 = "2K"
    case k4 = "4K"

    var id: String { rawValue }
    var title: String { rawValue }
}

struct GeminiRestoreOptions: Equatable, Sendable {
    var model: GeminiImageModel = .flash31
    var fidelity: Double = 0.5
    var imageSize: GeminiImageSize = .k2
}

enum GeminiCloudError: LocalizedError, Equatable {
    case missingAPIKey
    case invalidAPIKey
    case unauthorized
    case quotaExceeded
    case safetyBlocked(String)
    case noImageReturned(String?)
    case invalidResponse
    case apiError(String)
    case cancelled
    case networkError(String)

    var errorDescription: String? {
        switch self {
        case .missingAPIKey:
            return "Chưa có khóa API Google Gemini. Hãy dán khóa trong tab AI Đám mây."
        case .invalidAPIKey:
            return "Khóa API Google Gemini không hợp lệ. Hãy kiểm tra lại khóa tại Google AI Studio."
        case .unauthorized:
            return "Khóa API không có quyền hoặc chưa kích hoạt Google Cloud Billing cho mô hình này."
        case .quotaExceeded:
            return "Đã vượt quá hạn mức (quota) hoặc chưa bật thanh toán cho Gemini API."
        case .safetyBlocked(let reason):
            return "Google Gemini đã từ chối xử lý ảnh này do bộ lọc an toàn (\(reason))."
        case .noImageReturned(let note):
            if let note, !note.isEmpty {
                return "Gemini không trả về ảnh: \(note)"
            }
            return "Google Gemini không trả về dữ liệu ảnh kết quả."
        case .invalidResponse:
            return "Phản hồi từ máy chủ Google Gemini không hợp lệ."
        case .apiError(let detail):
            return "Lỗi từ Google Gemini API: \(detail)"
        case .cancelled:
            return "Đã hủy xử lý AI Đám mây."
        case .networkError(let detail):
            return "Lỗi mạng khi kết nối Google Gemini: \(detail)"
        }
    }
}

final class GeminiCloudEngine: @unchecked Sendable {
    static let shared = GeminiCloudEngine()

    static let apiBase = "https://generativelanguage.googleapis.com/v1beta/models"
    static let maxUploadDimension: CGFloat = 1600.0
    static let maxOutputDimension: CGFloat = 4096.0

    private static let supportedAspectRatios: [(label: String, value: Double)] = [
        ("1:1", 1.0),
        ("2:3", 2.0 / 3.0),
        ("3:2", 3.0 / 2.0),
        ("3:4", 3.0 / 4.0),
        ("4:3", 4.0 / 3.0),
        ("4:5", 4.0 / 5.0),
        ("5:4", 5.0 / 4.0),
        ("9:16", 9.0 / 16.0),
        ("16:9", 16.0 / 9.0)
    ]

    private let ciContext = CIContext(options: [.cacheIntermediates: false])
    private let srgb = CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()

    // MARK: Pure helpers (unit-testable)

    static func closestAspectRatio(for size: CGSize) -> String {
        guard size.width > 0, size.height > 0 else { return "1:1" }
        let actual = Double(size.width / size.height)
        var bestLabel = "1:1"
        var bestDistance = Double.greatestFiniteMagnitude
        for candidate in supportedAspectRatios {
            let distance = abs(log(actual / candidate.value))
            if distance < bestDistance {
                bestDistance = distance
                bestLabel = candidate.label
            }
        }
        return bestLabel
    }

    static func restorationPrompt(fidelity: Double) -> String {
        let clamped = min(max(fidelity, 0.0), 1.0)
        if clamped >= 0.7 {
            return """
            Restore and sharpen this blurred photograph cleanly while keeping strict fidelity to the original image. \
            Remove mild motion blur and out-of-focus softness on faces, eyes, hair, clothing, and background details. \
            Preserve exact facial features, expression, pose, framing, lighting, and natural colors without altering the subject's identity.
            """
        }
        if clamped >= 0.35 {
            return """
            Perform balanced photo restoration and deblurring on this image. \
            Recover sharp, natural details on the face, eyes, eyelashes, lips, hair strands, hands, clothing textures, and background, \
            removing motion blur and focus softness while faithfully preserving the person's identity, pose, composition, lighting, and colors.
            """
        }
        return """
        Perform high-detail photo restoration and aggressive deblurring on this heavily blurred image. \
        Reconstruct crisp, realistic textures for facial features, eyes, hair, skin, fingers, fabrics, and background details, \
        eliminating severe motion blur and compression artifacts while preserving the subject's likeness, pose, framing, lighting, and overall colors.
        """
    }

    static func buildRequestPayload(
        base64JPEG: String,
        aspectRatio: String,
        options: GeminiRestoreOptions
    ) -> [String: Any] {
        let prompt = restorationPrompt(fidelity: options.fidelity)
        var imageConfig: [String: Any] = [
            "aspectRatio": aspectRatio
        ]
        if options.model.supportsImageSize {
            imageConfig["imageSize"] = options.imageSize.rawValue
        }

        return [
            "contents": [
                [
                    "role": "user",
                    "parts": [
                        ["text": prompt],
                        [
                            "inlineData": [
                                "mimeType": "image/jpeg",
                                "data": base64JPEG
                            ]
                        ]
                    ]
                ]
            ],
            "generationConfig": [
                "responseModalities": ["TEXT", "IMAGE"],
                "imageConfig": imageConfig
            ]
        ]
    }

    static func parseGenerateContentResponse(from data: Data) throws -> Data {
        guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw GeminiCloudError.invalidResponse
        }

        if let feedback = json["promptFeedback"] as? [String: Any],
           let blockReason = feedback["blockReason"] as? String,
           !blockReason.isEmpty {
            throw GeminiCloudError.safetyBlocked(blockReason)
        }

        guard let candidates = json["candidates"] as? [[String: Any]],
              let first = candidates.first else {
            throw GeminiCloudError.noImageReturned(nil)
        }

        var textParts: [String] = []
        if let content = first["content"] as? [String: Any],
           let parts = content["parts"] as? [[String: Any]] {
            for part in parts {
                let inline = (part["inlineData"] as? [String: Any]) ?? (part["inline_data"] as? [String: Any])
                if let inline,
                   let base64String = inline["data"] as? String,
                   !base64String.isEmpty,
                   let decoded = Data(base64Encoded: base64String, options: .ignoreUnknownCharacters),
                   !decoded.isEmpty {
                    return decoded
                }
                if let text = part["text"] as? String, !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    textParts.append(text.trimmingCharacters(in: .whitespacesAndNewlines))
                }
            }
        }

        if let finishReason = first["finishReason"] as? String {
            let blockedReasons: Set<String> = ["SAFETY", "IMAGE_SAFETY", "PROHIBITED_CONTENT", "BLOCKLIST", "SPII"]
            if blockedReasons.contains(finishReason) {
                throw GeminiCloudError.safetyBlocked(finishReason)
            }
        }

        let summaryText = textParts.isEmpty ? nil : textParts.joined(separator: " ")
        throw GeminiCloudError.noImageReturned(summaryText)
    }

    static func extractAPIError(from data: Data, statusCode: Int) -> GeminiCloudError {
        let json = (try? JSONSerialization.jsonObject(with: data) as? [String: Any])
        let errObj = json?["error"] as? [String: Any]
        let message = (errObj?["message"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines)
        let details = errObj?["details"] as? [[String: Any]] ?? []
        let reasons = details.compactMap { $0["reason"] as? String }

        if reasons.contains("API_KEY_INVALID") {
            return .invalidAPIKey
        }
        if let message, message.localizedCaseInsensitiveContains("API key not valid") {
            return .invalidAPIKey
        }

        switch statusCode {
        case 401, 403:
            return .unauthorized
        case 429:
            return .quotaExceeded
        default:
            if let message, !message.isEmpty {
                return .apiError(message)
            }
            return .apiError("Mã lỗi HTTP \(statusCode)")
        }
    }

    // MARK: Cloud restore

    func restore(
        ciImage: CIImage,
        options: GeminiRestoreOptions,
        apiKey: String,
        onProgress: @escaping @Sendable (Double, String) -> Void
    ) async throws -> CIImage {
        let trimmedKey = apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedKey.isEmpty else {
            throw GeminiCloudError.missingAPIKey
        }

        let normalized = normalizeOrigin(of: ciImage)
        let aspectRatio = Self.closestAspectRatio(for: normalized.extent.size)

        onProgress(0.08, "Đang chuẩn bị ảnh để gửi tới Google Gemini...")
        let jpegData = try encodeUploadJPEG(from: normalized)
        let base64 = jpegData.base64EncodedString()

        try Task.checkCancellation()

        guard let endpoint = URL(string: "\(Self.apiBase)/\(options.model.rawValue):generateContent") else {
            throw GeminiCloudError.invalidResponse
        }

        var request = URLRequest(url: endpoint)
        request.httpMethod = "POST"
        request.timeoutInterval = 120
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue(trimmedKey, forHTTPHeaderField: "x-goog-api-key")
        let payload = Self.buildRequestPayload(base64JPEG: base64, aspectRatio: aspectRatio, options: options)
        request.httpBody = try JSONSerialization.data(withJSONObject: payload)

        onProgress(0.15, "Đang gửi ảnh tới \(options.model.shortTitle)...")

        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await URLSession.shared.data(for: request)
        } catch is CancellationError {
            throw CancellationError()
        } catch {
            if (error as NSError).code == NSURLErrorCancelled {
                throw CancellationError()
            }
            throw GeminiCloudError.networkError(error.localizedDescription)
        }

        try Task.checkCancellation()

        guard let http = response as? HTTPURLResponse else {
            throw GeminiCloudError.invalidResponse
        }
        guard (200...299).contains(http.statusCode) else {
            throw Self.extractAPIError(from: data, statusCode: http.statusCode)
        }

        onProgress(0.85, "Đang giải mã ảnh kết quả...")
        let outputBytes = try Self.parseGenerateContentResponse(from: data)

        guard let decoded = CIImage(data: outputBytes, options: [.applyOrientationProperty: true]) else {
            throw GeminiCloudError.invalidResponse
        }

        onProgress(1.0, "Hoàn tất.")
        return clampOutput(normalizeOrigin(of: decoded))
    }

    // MARK: Image helpers

    private func encodeUploadJPEG(from normalized: CIImage) throws -> Data {
        let extent = normalized.extent
        guard extent.width > 0, extent.height > 0 else {
            throw GeminiCloudError.invalidResponse
        }

        var working = normalized
        let longest = max(extent.width, extent.height)
        if longest > Self.maxUploadDimension {
            let scale = Self.maxUploadDimension / longest
            working = normalized.transformed(by: CGAffineTransform(scaleX: scale, y: scale))
        }

        let workExtent = working.extent
        guard let cg = ciContext.createCGImage(working, from: workExtent, format: .RGBA8, colorSpace: srgb),
              let data = UIImage(cgImage: cg).jpegData(compressionQuality: 0.90) else {
            throw GeminiCloudError.invalidResponse
        }
        return data
    }

    private func clampOutput(_ image: CIImage) -> CIImage {
        let extent = image.extent
        let longest = max(extent.width, extent.height)
        guard longest > Self.maxOutputDimension else { return image }
        let scale = Self.maxOutputDimension / longest
        let scaled = image.transformed(by: CGAffineTransform(scaleX: scale, y: scale))
        return normalizeOrigin(of: scaled)
    }

    private func normalizeOrigin(of image: CIImage) -> CIImage {
        let extent = image.extent
        guard !extent.isEmpty else { return image }
        if extent.origin.x == 0 && extent.origin.y == 0 {
            return image
        }
        return image.transformed(by: CGAffineTransform(translationX: -extent.origin.x, y: -extent.origin.y))
    }
}

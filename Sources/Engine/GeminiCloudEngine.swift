import CoreImage
import Foundation
import UIKit

struct GeminiModelInfo: Identifiable, Codable, Equatable, Hashable, Sendable {
    let id: String
    let displayName: String
    let description: String
    let isRecommendedImageModel: Bool

    var shortTitle: String {
        displayName.isEmpty ? id : displayName
    }

    var versionComponents: (major: Int, minor: Int) {
        Self.extractVersion(from: id)
    }

    var supportsImageSize: Bool {
        guard isRecommendedImageModel else { return false }
        let version = versionComponents
        if version.major >= 3 {
            return true
        }
        return id.lowercased().contains("nano-banana")
    }

    static func extractVersion(from modelID: String) -> (major: Int, minor: Int) {
        let lower = modelID.lowercased()
        if let regex = try? NSRegularExpression(pattern: #"gemini-(\d+)(?:\.(\d+))?"#),
           let match = regex.firstMatch(in: lower, range: NSRange(lower.startIndex..., in: lower)),
           let majorRange = Range(match.range(at: 1), in: lower),
           let major = Int(lower[majorRange]) {
            var minor = 0
            if match.range(at: 2).location != NSNotFound,
               let minorRange = Range(match.range(at: 2), in: lower),
               let parsedMinor = Int(lower[minorRange]) {
                minor = parsedMinor
            }
            return (major, minor)
        }
        if lower.contains("nano-banana") {
            return (3, 0)
        }
        return (0, 0)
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
    var model: GeminiModelInfo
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
    static let maxModelPages = 5

    private static let excludedModelKeywords = [
        "embedding",
        "-tts",
        "audio",
        "live",
        "aqa",
        "bison",
        "gecko",
        "veo",
        "lyria",
        "robotics",
        "computer-use"
    ]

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

    // MARK: Model discovery (unit-testable)

    static func parseModelsPage(from data: Data) throws -> (models: [GeminiModelInfo], nextPageToken: String?) {
        guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw GeminiCloudError.invalidResponse
        }

        let rawModels = json["models"] as? [[String: Any]] ?? []
        let nextPageToken = (json["nextPageToken"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines)
        let validNext = (nextPageToken?.isEmpty == false) ? nextPageToken : nil

        var parsed: [GeminiModelInfo] = []
        for entry in rawModels {
            guard let rawName = entry["name"] as? String else { continue }
            let methods = entry["supportedGenerationMethods"] as? [String] ?? []
            guard methods.contains("generateContent") else { continue }

            let id = rawName.hasPrefix("models/") ? String(rawName.dropFirst(7)) : rawName
            let trimmedID = id.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmedID.isEmpty else { continue }

            let lowerID = trimmedID.lowercased()
            if excludedModelKeywords.contains(where: { lowerID.contains($0) }) {
                continue
            }

            let displayName = (entry["displayName"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            let description = (entry["description"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            let lowerText = (displayName + " " + description).lowercased()

            let isImage = lowerID.contains("image")
                || lowerID.contains("nano-banana")
                || lowerText.contains("image generation")
                || lowerText.contains("image editing")
                || lowerText.contains("generate images")
                || lowerText.contains("nano banana")

            parsed.append(
                GeminiModelInfo(
                    id: trimmedID,
                    displayName: displayName.isEmpty ? trimmedID : displayName,
                    description: description,
                    isRecommendedImageModel: isImage
                )
            )
        }

        return (parsed, validNext)
    }

    static func sortModels(_ models: [GeminiModelInfo]) -> [GeminiModelInfo] {
        var seen = Set<String>()
        let unique = models.filter { seen.insert($0.id).inserted }
        return unique.sorted { lhs, rhs in
            if lhs.isRecommendedImageModel != rhs.isRecommendedImageModel {
                return lhs.isRecommendedImageModel && !rhs.isRecommendedImageModel
            }

            let lv = lhs.versionComponents
            let rv = rhs.versionComponents
            if lv.major != rv.major {
                return lv.major > rv.major
            }
            if lv.minor != rv.minor {
                return lv.minor > rv.minor
            }

            let lTier = tierRank(lhs.id)
            let rTier = tierRank(rhs.id)
            if lTier != rTier {
                return lTier > rTier
            }

            let lExp = lhs.id.lowercased().contains("exp")
            let rExp = rhs.id.lowercased().contains("exp")
            if lExp != rExp {
                return !lExp && rExp
            }

            return lhs.id < rhs.id
        }
    }

    private static func tierRank(_ modelID: String) -> Int {
        let lower = modelID.lowercased()
        if lower.contains("pro") { return 3 }
        if lower.contains("flash-lite") { return 1 }
        if lower.contains("flash") { return 2 }
        return 0
    }

    func fetchAvailableModels(apiKey: String) async throws -> [GeminiModelInfo] {
        let trimmedKey = apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedKey.isEmpty else {
            throw GeminiCloudError.missingAPIKey
        }

        var collected: [GeminiModelInfo] = []
        var pageToken: String?

        for _ in 0..<Self.maxModelPages {
            try Task.checkCancellation()

            var components = URLComponents(string: Self.apiBase)
            var queryItems = [URLQueryItem(name: "pageSize", value: "100")]
            if let pageToken, !pageToken.isEmpty {
                queryItems.append(URLQueryItem(name: "pageToken", value: pageToken))
            }
            components?.queryItems = queryItems

            guard let url = components?.url else {
                throw GeminiCloudError.invalidResponse
            }

            var request = URLRequest(url: url)
            request.httpMethod = "GET"
            request.timeoutInterval = 30
            request.setValue(trimmedKey, forHTTPHeaderField: "x-goog-api-key")

            let (data, response): (Data, URLResponse)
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

            guard let http = response as? HTTPURLResponse else {
                throw GeminiCloudError.invalidResponse
            }
            guard (200...299).contains(http.statusCode) else {
                throw Self.extractAPIError(from: data, statusCode: http.statusCode)
            }

            let page = try Self.parseModelsPage(from: data)
            collected.append(contentsOf: page.models)
            guard let next = page.nextPageToken else { break }
            pageToken = next
        }

        return Self.sortModels(collected)
    }

    // MARK: Pure payload helpers (unit-testable)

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
        options: GeminiRestoreOptions,
        includeImageConfig: Bool = true,
        includeImageSize: Bool? = nil
    ) -> [String: Any] {
        let prompt = restorationPrompt(fidelity: options.fidelity)
        var generationConfig: [String: Any] = [
            "responseModalities": ["TEXT", "IMAGE"]
        ]

        if includeImageConfig {
            var imageConfig: [String: Any] = [
                "aspectRatio": aspectRatio
            ]
            let useImageSize = includeImageSize ?? options.model.supportsImageSize
            if useImageSize {
                imageConfig["imageSize"] = options.imageSize.rawValue
            }
            generationConfig["imageConfig"] = imageConfig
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
            "generationConfig": generationConfig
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

        let rawID = options.model.id
        let cleanID = rawID.hasPrefix("models/") ? String(rawID.dropFirst(7)) : rawID
        guard let endpoint = URL(string: "\(Self.apiBase)/\(cleanID):generateContent") else {
            throw GeminiCloudError.invalidResponse
        }

        onProgress(0.15, "Đang gửi ảnh tới \(options.model.shortTitle)...")

        var includeConfig = true
        var includeSize = options.model.supportsImageSize
        var responseData: Data?

        for attempt in 0..<3 {
            let payload = Self.buildRequestPayload(
                base64JPEG: base64,
                aspectRatio: aspectRatio,
                options: options,
                includeImageConfig: includeConfig,
                includeImageSize: includeSize
            )

            var request = URLRequest(url: endpoint)
            request.httpMethod = "POST"
            request.timeoutInterval = 120
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            request.setValue(trimmedKey, forHTTPHeaderField: "x-goog-api-key")
            request.httpBody = try JSONSerialization.data(withJSONObject: payload)

            let (data, response): (Data, URLResponse)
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

            if (200...299).contains(http.statusCode) {
                responseData = data
                break
            }

            let parsedError = Self.extractAPIError(from: data, statusCode: http.statusCode)
            if http.statusCode == 400,
               attempt < 2,
               case .apiError(let detail) = parsedError,
               Self.isImageConfigRejection(detail) {
                if includeSize {
                    includeSize = false
                    continue
                }
                if includeConfig {
                    includeConfig = false
                    continue
                }
            }
            throw parsedError
        }

        guard let data = responseData else {
            throw GeminiCloudError.invalidResponse
        }

        onProgress(0.85, "Đang giải mã ảnh kết quả...")
        let outputBytes = try Self.parseGenerateContentResponse(from: data)

        guard let decoded = CIImage(data: outputBytes, options: [.applyOrientationProperty: true]) else {
            throw GeminiCloudError.invalidResponse
        }

        onProgress(1.0, "Hoàn tất.")
        return clampOutput(normalizeOrigin(of: decoded))
    }

    private static func isImageConfigRejection(_ message: String) -> Bool {
        let lower = message.lowercased()
        return lower.contains("imagesize")
            || lower.contains("image_size")
            || lower.contains("imageconfig")
            || lower.contains("image_config")
            || lower.contains("aspectratio")
            || lower.contains("aspect_ratio")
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

import CoreImage
import Foundation
import UIKit

enum CloudAIModel: String, CaseIterable, Identifiable, Codable, Sendable {
    case codeFormer
    case clarityUpscaler

    var id: String { rawValue }

    var title: String {
        switch self {
        case .codeFormer: return "CodeFormer (Mặt mờ nặng)"
        case .clarityUpscaler: return "Clarity Upscaler (Toàn ảnh)"
        }
    }

    var shortTitle: String {
        switch self {
        case .codeFormer: return "CodeFormer"
        case .clarityUpscaler: return "Clarity"
        }
    }

    var subtitle: String {
        switch self {
        case .codeFormer: return "Chuyên cứu khuôn mặt nhòe nặng và làm nét nền, chạy nhanh"
        case .clarityUpscaler: return "Khuếch tán vẽ lại sắc nét mặt, tóc, quần áo như Remini"
        }
    }

    var owner: String {
        switch self {
        case .codeFormer: return "sczhou"
        case .clarityUpscaler: return "philz1337x"
        }
    }

    var name: String {
        switch self {
        case .codeFormer: return "codeformer"
        case .clarityUpscaler: return "clarity-upscaler"
        }
    }

    var fallbackVersion: String? {
        switch self {
        case .codeFormer:
            return "cc4956dd26fa5a7185d5660cc9100fab1b8070a1d1654a8bb5eb6d443b020bb2"
        case .clarityUpscaler:
            return nil
        }
    }
}

struct CloudRestoreOptions: Equatable, Sendable {
    var model: CloudAIModel = .codeFormer
    var fidelity: Double = 0.5
    var upscaleFactor: Int = 2
}

enum ReplicateCloudError: LocalizedError {
    case missingToken
    case unauthorized
    case paymentRequired
    case invalidResponse
    case predictionFailed(String)
    case timeout
    case cancelled
    case networkError(String)

    var errorDescription: String? {
        switch self {
        case .missingToken:
            return "Chưa có khóa API Replicate. Hãy nhập khóa trong tab AI Đám mây."
        case .unauthorized:
            return "Khóa API Replicate không hợp lệ hoặc đã bị thu hồi."
        case .paymentRequired:
            return "Tài khoản Replicate chưa có số dư hoặc chưa cấu hình thanh toán."
        case .invalidResponse:
            return "Phản hồi từ máy chủ Replicate không hợp lệ."
        case .predictionFailed(let detail):
            return "AI Đám mây xử lý thất bại: \(detail)"
        case .timeout:
            return "AI Đám mây xử lý quá lâu. Hãy thử lại sau."
        case .cancelled:
            return "Đã hủy xử lý AI Đám mây."
        case .networkError(let detail):
            return "Lỗi mạng khi kết nối AI Đám mây: \(detail)"
        }
    }
}

struct ReplicatePredictionStatus: Equatable, Sendable {
    let id: String
    let status: String
    let errorMessage: String?
    let outputURLs: [String]

    var isSucceeded: Bool { status == "succeeded" }
    var isFailed: Bool { status == "failed" || status == "canceled" }
    var isTerminal: Bool { isSucceeded || isFailed }
}

final class ReplicateCloudEngine: @unchecked Sendable {
    static let shared = ReplicateCloudEngine()

    static let apiBase = "https://api.replicate.com/v1"
    static let maxUploadDimension: CGFloat = 1600.0
    static let maxOutputDimension: CGFloat = 4096.0
    static let pollIntervalSeconds: Double = 1.5
    static let timeoutSeconds: Double = 180.0

    private let lock = NSLock()
    private var cachedVersions: [CloudAIModel: String] = [:]
    private let ciContext = CIContext(options: [.cacheIntermediates: false])
    private let srgb = CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()

    // MARK: Pure helpers (unit-testable)

    static func buildMultipartFileBody(
        imageData: Data,
        filename: String,
        mimeType: String,
        boundary: String
    ) -> Data {
        var body = Data()
        func append(_ string: String) {
            if let data = string.data(using: .utf8) {
                body.append(data)
            }
        }
        append("--\(boundary)\r\n")
        append("Content-Disposition: form-data; name=\"content\"; filename=\"\(filename)\"\r\n")
        append("Content-Type: \(mimeType)\r\n\r\n")
        body.append(imageData)
        append("\r\n--\(boundary)--\r\n")
        return body
    }

    static func buildPredictionInput(imageURL: String, options: CloudRestoreOptions) -> [String: Any] {
        let fidelity = min(max(options.fidelity, 0.0), 1.0)
        let upscale = min(max(options.upscaleFactor, 1), 4)

        switch options.model {
        case .codeFormer:
            return [
                "image": imageURL,
                "codeformer_fidelity": fidelity,
                "background_enhance": true,
                "face_upsample": true,
                "upscale": upscale
            ]
        case .clarityUpscaler:
            let creativity = 0.15 + (1.0 - fidelity) * 0.35
            let resemblance = 0.5 + fidelity * 0.5
            return [
                "image": imageURL,
                "prompt": "masterpiece, best quality, highres, sharp focus, natural skin texture",
                "negative_prompt": "(worst quality, low quality, normal quality:2), blurry, motion blur, out of focus",
                "scale_factor": upscale,
                "creativity": creativity,
                "resemblance": resemblance,
                "dynamic": 6,
                "output_format": "png"
            ]
        }
    }

    static func parsePredictionStatus(from data: Data) throws -> ReplicatePredictionStatus {
        guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let id = json["id"] as? String,
              let status = json["status"] as? String else {
            throw ReplicateCloudError.invalidResponse
        }

        var errorMessage: String?
        if let text = json["error"] as? String, !text.isEmpty {
            errorMessage = text
        }

        var urls: [String] = []
        if let single = json["output"] as? String {
            urls = [single]
        } else if let array = json["output"] as? [String] {
            urls = array
        }

        return ReplicatePredictionStatus(id: id, status: status, errorMessage: errorMessage, outputURLs: urls)
    }

    // MARK: Cloud restore

    func restore(
        ciImage: CIImage,
        options: CloudRestoreOptions,
        apiToken: String,
        onProgress: @escaping @Sendable (Double, String) -> Void
    ) async throws -> CIImage {
        let token = apiToken.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !token.isEmpty else {
            throw ReplicateCloudError.missingToken
        }

        onProgress(0.05, "Đang chuẩn bị ảnh để gửi lên máy chủ...")
        let jpegData = try encodeUploadJPEG(from: ciImage)

        try Task.checkCancellation()
        onProgress(0.12, "Đang tải ảnh lên Replicate...")
        let fileURL = try await uploadFile(jpegData, token: token)

        try Task.checkCancellation()
        onProgress(0.25, "Đang khởi tạo mô hình \(options.model.shortTitle)...")
        let version = try await resolveVersion(for: options.model, token: token)

        let input = Self.buildPredictionInput(imageURL: fileURL, options: options)
        let created = try await createPrediction(version: version, input: input, token: token)

        onProgress(0.32, "AI Đám mây đang xử lý ảnh...")
        let finalStatus = try await pollPrediction(id: created.id, token: token) { fraction in
            onProgress(0.32 + fraction * 0.58, "AI Đám mây đang xử lý ảnh...")
        }

        guard let outputString = finalStatus.outputURLs.first, let outputURL = URL(string: outputString) else {
            throw ReplicateCloudError.invalidResponse
        }

        try Task.checkCancellation()
        onProgress(0.92, "Đang tải ảnh kết quả...")
        let resultData = try await downloadOutput(from: outputURL)

        guard let decoded = CIImage(data: resultData, options: [.applyOrientationProperty: true]) else {
            throw ReplicateCloudError.invalidResponse
        }
        onProgress(1.0, "Hoàn tất.")
        return clampOutput(normalizeOrigin(of: decoded))
    }

    // MARK: Networking

    private func authorizedRequest(url: URL, method: String, token: String) -> URLRequest {
        var request = URLRequest(url: url)
        request.httpMethod = method
        request.timeoutInterval = 60
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        return request
    }

    private func perform(_ request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        do {
            let (data, response) = try await URLSession.shared.data(for: request)
            guard let http = response as? HTTPURLResponse else {
                throw ReplicateCloudError.invalidResponse
            }
            switch http.statusCode {
            case 200...299:
                return (data, http)
            case 401, 403:
                throw ReplicateCloudError.unauthorized
            case 402:
                throw ReplicateCloudError.paymentRequired
            default:
                let detail = Self.extractErrorDetail(from: data) ?? "Mã lỗi \(http.statusCode)"
                throw ReplicateCloudError.predictionFailed(detail)
            }
        } catch let error as ReplicateCloudError {
            throw error
        } catch is CancellationError {
            throw CancellationError()
        } catch {
            if (error as NSError).code == NSURLErrorCancelled {
                throw CancellationError()
            }
            throw ReplicateCloudError.networkError(error.localizedDescription)
        }
    }

    private static func extractErrorDetail(from data: Data) -> String? {
        guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return nil }
        if let detail = json["detail"] as? String, !detail.isEmpty { return detail }
        if let title = json["title"] as? String, !title.isEmpty { return title }
        return nil
    }

    private func uploadFile(_ jpegData: Data, token: String) async throws -> String {
        guard let url = URL(string: "\(Self.apiBase)/files") else {
            throw ReplicateCloudError.invalidResponse
        }
        let boundary = "QuickPhotosBoundary-\(UUID().uuidString)"
        var request = authorizedRequest(url: url, method: "POST", token: token)
        request.timeoutInterval = 120
        request.setValue("multipart/form-data; boundary=\(boundary)", forHTTPHeaderField: "Content-Type")
        request.httpBody = Self.buildMultipartFileBody(
            imageData: jpegData,
            filename: "quickphotos.jpg",
            mimeType: "image/jpeg",
            boundary: boundary
        )

        let (data, _) = try await perform(request)
        guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let urls = json["urls"] as? [String: Any] else {
            throw ReplicateCloudError.invalidResponse
        }
        if let get = urls["get"] as? String, !get.isEmpty {
            return get
        }
        if let download = urls["download"] as? String, !download.isEmpty {
            return download
        }
        throw ReplicateCloudError.invalidResponse
    }

    private func resolveVersion(for model: CloudAIModel, token: String) async throws -> String {
        lock.lock()
        let cached = cachedVersions[model]
        lock.unlock()
        if let cached {
            return cached
        }

        if let url = URL(string: "\(Self.apiBase)/models/\(model.owner)/\(model.name)") {
            do {
                let request = authorizedRequest(url: url, method: "GET", token: token)
                let (data, _) = try await perform(request)
                if let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                   let latest = json["latest_version"] as? [String: Any],
                   let versionID = latest["id"] as? String,
                   !versionID.isEmpty {
                    lock.lock()
                    cachedVersions[model] = versionID
                    lock.unlock()
                    return versionID
                }
            } catch let error as ReplicateCloudError {
                switch error {
                case .unauthorized, .paymentRequired:
                    throw error
                default:
                    break
                }
            } catch is CancellationError {
                throw CancellationError()
            }
        }

        if let fallback = model.fallbackVersion {
            return fallback
        }
        throw ReplicateCloudError.invalidResponse
    }

    private func createPrediction(
        version: String,
        input: [String: Any],
        token: String
    ) async throws -> ReplicatePredictionStatus {
        guard let url = URL(string: "\(Self.apiBase)/predictions") else {
            throw ReplicateCloudError.invalidResponse
        }
        var request = authorizedRequest(url: url, method: "POST", token: token)
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        let payload: [String: Any] = ["version": version, "input": input]
        request.httpBody = try JSONSerialization.data(withJSONObject: payload)

        let (data, _) = try await perform(request)
        return try Self.parsePredictionStatus(from: data)
    }

    private func pollPrediction(
        id: String,
        token: String,
        onFraction: @escaping @Sendable (Double) -> Void
    ) async throws -> ReplicatePredictionStatus {
        guard let url = URL(string: "\(Self.apiBase)/predictions/\(id)") else {
            throw ReplicateCloudError.invalidResponse
        }

        let started = Date()
        while true {
            if Task.isCancelled {
                await cancelPrediction(id: id, token: token)
                throw CancellationError()
            }

            let elapsed = Date().timeIntervalSince(started)
            if elapsed > Self.timeoutSeconds {
                await cancelPrediction(id: id, token: token)
                throw ReplicateCloudError.timeout
            }

            let request = authorizedRequest(url: url, method: "GET", token: token)
            let status: ReplicatePredictionStatus
            do {
                let (data, _) = try await perform(request)
                status = try Self.parsePredictionStatus(from: data)
            } catch is CancellationError {
                await cancelPrediction(id: id, token: token)
                throw CancellationError()
            }

            if status.isSucceeded {
                return status
            }
            if status.isFailed {
                throw ReplicateCloudError.predictionFailed(status.errorMessage ?? "Mô hình không trả về kết quả.")
            }

            onFraction(min(elapsed / Self.timeoutSeconds, 0.95))

            do {
                try await Task.sleep(for: .seconds(Self.pollIntervalSeconds))
            } catch {
                await cancelPrediction(id: id, token: token)
                throw CancellationError()
            }
        }
    }

    private func cancelPrediction(id: String, token: String) async {
        guard let url = URL(string: "\(Self.apiBase)/predictions/\(id)/cancel") else { return }
        let request = authorizedRequest(url: url, method: "POST", token: token)
        _ = try? await URLSession.shared.data(for: request)
    }

    private func downloadOutput(from url: URL) async throws -> Data {
        do {
            var request = URLRequest(url: url)
            request.timeoutInterval = 120
            let (data, response) = try await URLSession.shared.data(for: request)
            if let http = response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
                throw ReplicateCloudError.networkError("Không tải được ảnh kết quả (mã \(http.statusCode)).")
            }
            return data
        } catch let error as ReplicateCloudError {
            throw error
        } catch is CancellationError {
            throw CancellationError()
        } catch {
            if (error as NSError).code == NSURLErrorCancelled {
                throw CancellationError()
            }
            throw ReplicateCloudError.networkError(error.localizedDescription)
        }
    }

    // MARK: Image helpers

    private func encodeUploadJPEG(from image: CIImage) throws -> Data {
        let normalized = normalizeOrigin(of: image)
        let extent = normalized.extent
        guard extent.width > 0, extent.height > 0 else {
            throw ReplicateCloudError.invalidResponse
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
            throw ReplicateCloudError.invalidResponse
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

import Foundation
import Photos

enum PhotoLibraryError: LocalizedError {
    case permissionDenied
    case saveFailed(String)

    var errorDescription: String? {
        switch self {
        case .permissionDenied:
            return "Ứng dụng chưa được cấp quyền lưu ảnh vào Thư viện. Vui lòng bật quyền trong Cài đặt."
        case .saveFailed(let reason):
            return "Không thể lưu ảnh: \(reason)"
        }
    }
}

enum PhotoLibraryService {
    static func ensureAddOnlyAuthorization() async throws {
        let status = await PHPhotoLibrary.requestAuthorization(for: .addOnly)
        guard status == .authorized || status == .limited else {
            throw PhotoLibraryError.permissionDenied
        }
    }

    static func saveImageData(_ data: Data, format: ExportFormat) async throws {
        try await ensureAddOnlyAuthorization()

        let tempURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("QuickPhotos-\(UUID().uuidString)")
            .appendingPathExtension(format.fileExtension)

        try data.write(to: tempURL, options: .atomic)
        defer {
            try? FileManager.default.removeItem(at: tempURL)
        }

        do {
            try await PHPhotoLibrary.shared().performChanges {
                let request = PHAssetCreationRequest.forAsset()
                request.addResource(with: .photo, fileURL: tempURL, options: nil)
            }
        } catch {
            throw PhotoLibraryError.saveFailed(error.localizedDescription)
        }
    }
}

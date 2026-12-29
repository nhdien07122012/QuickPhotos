import CoreImage
import Foundation
import PhotosUI
import SwiftUI
import UIKit

struct BatchProcessResult: Equatable, Sendable {
    let total: Int
    let succeeded: Int
    let failed: Int
    let wasCancelled: Bool
}

final class BatchEditProcessor: @unchecked Sendable {
    static let shared = BatchEditProcessor()

    static func processSinglePhotoData(
        _ data: Data,
        parameters: EditParameters,
        format: ExportFormat = .heic,
        quality: Double = 0.92,
        engine: PhotoEditorEngine = .shared
    ) -> (data: Data, actualFormat: ExportFormat)? {
        autoreleasepool {
            guard let sourceCI = engine.makeSourceCIImage(from: data) else {
                return nil
            }
            let metadata = MetadataPreserver.extractMetadata(from: data)
            var mask: CIImage?
            if parameters.background.isActive || parameters.skin.isActive {
                mask = try? SubjectMaskGenerator.generateMask(for: sourceCI)
            }
            var skinProtectionMask: CIImage?
            if parameters.skin.isActive && parameters.skin.protectEyesAndLips {
                skinProtectionMask = SkinRetouchMaskBuilder.generateFeatureProtectionMask(for: sourceCI)
            }
            return engine.exportImageData(
                from: sourceCI,
                parameters: parameters,
                originalMetadata: metadata,
                format: format,
                quality: quality,
                subjectMask: mask,
                skinProtectionMask: skinProtectionMask
            )
        }
    }

    static func renderPreviewThumbnail(
        from data: Data,
        parameters: EditParameters,
        maxDimension: CGFloat = 160,
        engine: PhotoEditorEngine = .shared
    ) -> UIImage? {
        autoreleasepool {
            guard let sourceCI = engine.makeSourceCIImage(from: data) else {
                return nil
            }
            let proxy = engine.makeProxyImage(from: sourceCI, maxDimension: maxDimension)
            var mask: CIImage?
            if parameters.background.isActive || parameters.skin.isActive {
                mask = try? SubjectMaskGenerator.generateMask(for: proxy)
            }
            var skinProtectionMask: CIImage?
            if parameters.skin.isActive && parameters.skin.protectEyesAndLips {
                skinProtectionMask = SkinRetouchMaskBuilder.generateFeatureProtectionMask(for: proxy)
            }
            return engine.renderUIImage(
                from: proxy,
                parameters: parameters,
                subjectMask: mask,
                skinProtectionMask: skinProtectionMask
            )
        }
    }

    func processAndSave(
        items: [PhotosPickerItem],
        parameters: EditParameters,
        format: ExportFormat,
        quality: Double = 0.92,
        onProgress: @escaping @Sendable (Int, Int, String) -> Void
    ) async throws -> BatchProcessResult {
        try await PhotoLibraryService.ensureAddOnlyAuthorization()

        let total = items.count
        var succeeded = 0
        var failed = 0
        var wasCancelled = false

        for (index, item) in items.enumerated() {
            if Task.isCancelled {
                wasCancelled = true
                break
            }

            onProgress(index, total, "Đang xử lý ảnh \(index + 1)/\(total)...")

            do {
                guard let imageData = try await item.loadTransferable(type: Data.self) else {
                    failed += 1
                    onProgress(index + 1, total, "Đang xử lý ảnh \(index + 1)/\(total)...")
                    continue
                }

                if Task.isCancelled {
                    wasCancelled = true
                    break
                }

                let encoded = await Task.detached(priority: .userInitiated) {
                    Self.processSinglePhotoData(
                        imageData,
                        parameters: parameters,
                        format: format,
                        quality: quality
                    )
                }.value

                guard let encoded else {
                    failed += 1
                    onProgress(index + 1, total, "Đang xử lý ảnh \(index + 1)/\(total)...")
                    continue
                }

                try await PhotoLibraryService.saveImageData(encoded.data, format: encoded.actualFormat)
                succeeded += 1
            } catch is CancellationError {
                wasCancelled = true
                break
            } catch {
                failed += 1
            }

            onProgress(index + 1, total, "Đang xử lý ảnh \(index + 1)/\(total)...")
        }

        return BatchProcessResult(
            total: total,
            succeeded: succeeded,
            failed: failed,
            wasCancelled: wasCancelled
        )
    }
}

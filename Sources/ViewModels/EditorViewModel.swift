import CoreImage
import Foundation
import Observation
import UIKit

struct StatusBanner: Equatable, Identifiable {
    enum Style: Equatable {
        case success
        case error
        case info

        var symbolName: String {
            switch self {
            case .success:
                return "checkmark.circle.fill"
            case .error:
                return "exclamationmark.triangle.fill"
            case .info:
                return "info.circle.fill"
            }
        }
    }

    let id = UUID()
    let message: String
    let style: Style
}

@MainActor
@Observable
final class EditorViewModel {
    private let engine: PhotoEditorEngine

    var selectedCategory: AdjustmentCategory = .light
    var parameters: EditParameters = .identity
    var originalPreviewUIImage: UIImage?
    var renderedPreviewUIImage: UIImage?
    var isComparingOriginal = false
    var isLoadingPhoto = false
    var isExporting = false
    var statusBanner: StatusBanner?
    var exportFormat: ExportFormat = .heic
    var exportQuality: Double = 0.92

    private var originalCIImage: CIImage?
    private var proxyCIImage: CIImage?
    private var originalMetadata: [CFString: Any]?

    private var undoStack: [EditParameters] = []
    private var redoStack: [EditParameters] = []
    private var pendingUndoSnapshot: EditParameters?

    private var renderTask: Task<Void, Never>?
    private var bannerTask: Task<Void, Never>?

    init(engine: PhotoEditorEngine = .shared) {
        self.engine = engine
    }

    var hasImage: Bool {
        proxyCIImage != nil
    }

    var canUndo: Bool {
        !undoStack.isEmpty
    }

    var canRedo: Bool {
        !redoStack.isEmpty
    }

    var displayedUIImage: UIImage? {
        if isComparingOriginal {
            return originalPreviewUIImage
        }
        return renderedPreviewUIImage ?? originalPreviewUIImage
    }

    func loadImage(from data: Data) {
        isLoadingPhoto = true
        renderTask?.cancel()

        let engine = self.engine
        Task.detached(priority: .userInitiated) {
            guard let sourceCI = engine.makeSourceCIImage(from: data) else {
                await MainActor.run {
                    self.isLoadingPhoto = false
                    self.showBanner("Không thể đọc định dạng ảnh này.", style: .error)
                }
                return
            }

            let proxyCI = engine.makeProxyImage(from: sourceCI, maxDimension: 1400)
            let metadata = MetadataPreserver.extractMetadata(from: data)
            let initialPreview = engine.renderUIImage(from: proxyCI, parameters: .identity)

            await MainActor.run {
                self.originalCIImage = sourceCI
                self.proxyCIImage = proxyCI
                self.originalMetadata = metadata
                self.parameters = .identity
                self.undoStack.removeAll()
                self.redoStack.removeAll()
                self.pendingUndoSnapshot = nil
                self.originalPreviewUIImage = initialPreview
                self.renderedPreviewUIImage = initialPreview
                self.isLoadingPhoto = false
            }
        }
    }

    func beginSliderEditing() {
        if pendingUndoSnapshot == nil {
            pendingUndoSnapshot = parameters
        }
    }

    func updateParameter(_ value: Double, for control: AdjustmentControl) {
        parameters.setValue(value, for: control)
        schedulePreviewRender()
    }

    func endSliderEditing() {
        guard let snapshot = pendingUndoSnapshot else { return }
        pendingUndoSnapshot = nil
        guard snapshot != parameters else { return }
        pushUndoState(snapshot)
    }

    func resetSingle(_ control: AdjustmentControl) {
        let current = parameters.value(for: control)
        guard abs(current - control.defaultValue) > 0.0001 else { return }
        pushUndoState(parameters)
        parameters.setValue(control.defaultValue, for: control)
        schedulePreviewRender()
    }

    func resetAll() {
        guard !parameters.isIdentity else { return }
        pushUndoState(parameters)
        parameters = .identity
        schedulePreviewRender()
        showBanner("Đã đặt lại toàn bộ thông số.", style: .info)
    }

    func applyAutoEnhance() {
        guard let proxyCIImage else { return }
        pushUndoState(parameters)
        let suggested = engine.autoEnhanceParameters(for: proxyCIImage)
        parameters = suggested
        schedulePreviewRender()
        showBanner("Đã cân bằng tự động ánh sáng và màu sắc.", style: .info)
    }

    func undo() {
        guard let previous = undoStack.popLast() else { return }
        redoStack.append(parameters)
        parameters = previous
        schedulePreviewRender()
    }

    func redo() {
        guard let next = redoStack.popLast() else { return }
        undoStack.append(parameters)
        parameters = next
        schedulePreviewRender()
    }

    func saveEditedPhoto() {
        guard let originalCIImage, !isExporting else { return }
        isExporting = true

        let currentParameters = parameters
        let metadata = originalMetadata
        let format = exportFormat
        let quality = exportQuality
        let engine = self.engine

        Task {
            do {
                let encoded = await Task.detached(priority: .userInitiated) {
                    engine.exportImageData(
                        from: originalCIImage,
                        parameters: currentParameters,
                        originalMetadata: metadata,
                        format: format,
                        quality: quality
                    )
                }.value

                guard let encoded else {
                    self.isExporting = false
                    self.showBanner("Không thể kết xuất tệp ảnh độ phân giải gốc.", style: .error)
                    return
                }

                try await PhotoLibraryService.saveImageData(encoded.data, format: encoded.actualFormat)
                self.isExporting = false
                self.showBanner("Đã lưu ảnh vào Thư viện ảnh.", style: .success)
            } catch {
                self.isExporting = false
                self.showBanner(error.localizedDescription, style: .error)
            }
        }
    }

    private func pushUndoState(_ snapshot: EditParameters) {
        undoStack.append(snapshot)
        if undoStack.count > 30 {
            undoStack.removeFirst()
        }
        redoStack.removeAll()
    }

    private func schedulePreviewRender() {
        guard let proxyCIImage else { return }
        let currentParameters = parameters
        let engine = self.engine

        renderTask?.cancel()
        renderTask = Task.detached(priority: .userInitiated) {
            if Task.isCancelled { return }
            let rendered = engine.renderUIImage(from: proxyCIImage, parameters: currentParameters)
            if Task.isCancelled { return }
            await MainActor.run {
                if !Task.isCancelled {
                    self.renderedPreviewUIImage = rendered
                }
            }
        }
    }

    private func showBanner(_ message: String, style: StatusBanner.Style) {
        bannerTask?.cancel()
        statusBanner = StatusBanner(message: message, style: style)
        bannerTask = Task {
            try? await Task.sleep(for: .seconds(2.5))
            if !Task.isCancelled {
                self.statusBanner = nil
            }
        }
    }
}

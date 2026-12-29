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

enum AdvancedSubTab: String, CaseIterable, Identifiable, Sendable {
    case tone
    case color
    case effects
    case beauty
    case enhance

    var id: String { rawValue }

    var title: String {
        switch self {
        case .tone: return "Sắc độ"
        case .color: return "Màu sắc"
        case .effects: return "Hiệu ứng"
        case .beauty: return "Làm đẹp"
        case .enhance: return "Siêu nét"
        }
    }

    var symbolName: String {
        switch self {
        case .tone: return "slider.horizontal.3"
        case .color: return "paintpalette"
        case .effects: return "sparkles"
        case .beauty: return "face.smiling"
        case .enhance: return "wand.and.stars"
        }
    }
}

enum AIEnhanceMode: String, CaseIterable, Identifiable, Sendable {
    case faceRestore
    case upscale
    case cloudPro

    var id: String { rawValue }

    var title: String {
        switch self {
        case .faceRestore: return "Khuôn mặt"
        case .upscale: return "Tăng nét"
        case .cloudPro: return "AI Đám mây"
        }
    }

    var symbolName: String {
        switch self {
        case .faceRestore: return "face.smiling"
        case .upscale: return "sparkles.rectangle.stack"
        case .cloudPro: return "cloud.bolt"
        }
    }
}

@MainActor
@Observable
final class EditorViewModel {
    private let engine: PhotoEditorEngine
    private let presetStore: PresetStore

    var selectedTab: EditorTab = .adjust
    var selectedBasicControl: AdjustmentControl = .exposure
    var selectedAdvancedSubTab: AdvancedSubTab = .color
    var selectedCategory: AdjustmentCategory = .light
    var selectedHSLChannel: HSLColorChannel = .red

    var parameters: EditParameters = .identity
    var originalPreviewUIImage: UIImage?
    var renderedPreviewUIImage: UIImage?
    var originalImageSize: CGSize?
    var histogramData: HistogramData?
    var showHistogram = false

    var presets: [PhotoPreset] = []
    var activePresetID: UUID?
    var activePresetBaseParameters: EditParameters?
    var presetIntensity: Double = 1.0
    var presetThumbnails: [UUID: UIImage] = [:]

    var isComparingOriginal = false
    var isLoadingPhoto = false
    var isGeneratingMask = false
    var maskErrorMessage: String?
    var isPreparingSkinMasks = false
    var detectedFaceCountForBeauty = 0
    var selectedUpscaleFactor: AIUpscaleFactor = .x2
    var isRunningAIUpscale = false
    var aiUpscaleProgress: Double = 0.0
    var aiUpscaleStatusText = ""
    var aiUpscaledSize: CGSize?
    var aiResultSummary = ""

    var selectedEnhanceMode: AIEnhanceMode = .faceRestore
    var isGFPGANInstalled = false
    var gfpganDiskSizeMB = 0
    var isDownloadingGFPGAN = false
    var gfpganDownloadProgress: Double = 0.0
    var gfpganDownloadStatus = ""
    var faceRestoreStrength: Double = 0.85
    var combineFaceWithUpscale = false

    var availableGeminiModels: [GeminiModelInfo] = []
    var selectedGeminiModelID: String = UserDefaults.standard.string(forKey: "QuickPhotos.selectedGeminiModelID") ?? ""
    var showAllGeminiModels = false
    var isLoadingGeminiModels = false
    var geminiModelsError: String?
    var cloudFidelity: Double = 0.5
    var geminiImageSize: GeminiImageSize = .k2
    var hasGeminiAPIKey = false
    var maskedGeminiAPIKey = ""

    var displayedGeminiModels: [GeminiModelInfo] {
        if showAllGeminiModels {
            return availableGeminiModels
        }
        let imageOnly = availableGeminiModels.filter(\.isRecommendedImageModel)
        return imageOnly.isEmpty ? availableGeminiModels : imageOnly
    }

    var selectedGeminiModel: GeminiModelInfo? {
        if let matched = displayedGeminiModels.first(where: { $0.id == selectedGeminiModelID }) {
            return matched
        }
        if let anyMatch = availableGeminiModels.first(where: { $0.id == selectedGeminiModelID }) {
            return anyMatch
        }
        return displayedGeminiModels.first
    }

    var hasNonImageModelsHidden: Bool {
        availableGeminiModels.contains { !$0.isRecommendedImageModel }
            && availableGeminiModels.contains { $0.isRecommendedImageModel }
    }

    var isExporting = false
    var statusBanner: StatusBanner?
    var exportFormat: ExportFormat = .heic
    var exportQuality: Double = 0.92
    var copiedParameters: EditParameters?

    var isBackupFolderLinked = false
    var backupFolderName: String?
    var lastBackupDate: Date?
    var backupUseSubfolder: Bool = PresetBackupManager.shared.useSubfolder {
        didSet {
            PresetBackupManager.shared.useSubfolder = backupUseSubfolder
        }
    }
    var autoBackupEnabled: Bool = PresetBackupManager.shared.autoBackupEnabled {
        didSet {
            PresetBackupManager.shared.autoBackupEnabled = autoBackupEnabled
        }
    }

    private static let copiedParametersKey = "QuickPhotos.copiedEditParameters"

    var currentProxyForStylePreview: CIImage? {
        proxyCIImage
    }

    var hasCopiedParameters: Bool {
        copiedParameters != nil
    }

    var activePresetName: String? {
        guard let activePresetID else { return nil }
        return presets.first(where: { $0.id == activePresetID })?.name
    }

    private var baseOriginalCIImage: CIImage?
    private var aiUpscaledCIImage: CIImage?
    private var proxyCIImage: CIImage?
    private var interactiveProxyCIImage: CIImage?
    private var baseComparisonProxyCIImage: CIImage?
    private var proxySubjectMask: CIImage?
    private var proxySkinProtectionMask: CIImage?
    private var originalMetadata: [CFString: Any]?

    var liveDisplayCIImage: CIImage?
    var isInteractivelyEditing = false
    var activeHUDLabel: String?

    private var undoStack: [EditParameters] = []
    private var redoStack: [EditParameters] = []
    private var pendingUndoSnapshot: EditParameters?

    private var renderTask: Task<Void, Never>?
    private var histogramTask: Task<Void, Never>?
    private var lastHistogramUpdate: Date = .distantPast
    private var upscaleTask: Task<Void, Never>?
    private var geminiModelsTask: Task<Void, Never>?
    private var gfpganDownloadTask: Task<Void, Never>?
    private var skinMaskTask: Task<Void, Never>?
    private var thumbnailTask: Task<Void, Never>?
    private var bannerTask: Task<Void, Never>?

    private var activeOriginalCIImage: CIImage? {
        aiUpscaledCIImage ?? baseOriginalCIImage
    }

    var isAIUpscaleApplied: Bool {
        aiUpscaledCIImage != nil
    }

    var isAIModelAvailable: Bool {
        NeuralUpscalerEngine.shared.isModelAvailable
    }

    init(engine: PhotoEditorEngine = .shared, presetStore: PresetStore = .shared) {
        self.engine = engine
        self.presetStore = presetStore
        self.presets = presetStore.loadAllPresets()
        if let storedData = UserDefaults.standard.data(forKey: Self.copiedParametersKey),
           let decoded = try? JSONDecoder().decode(EditParameters.self, from: storedData) {
            self.copiedParameters = decoded
        }
        refreshGFPGANStatus()
        refreshGeminiAPIKeyStatus()
        refreshBackupStatus()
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

    var displayedCIImage: CIImage? {
        if isComparingOriginal {
            guard let base = baseComparisonProxyCIImage ?? proxyCIImage else { return nil }
            return engine.applyCropTransform(parameters.crop, to: base)
        }
        return liveDisplayCIImage ?? proxyCIImage
    }

    var builtInPresets: [PhotoPreset] {
        presets.filter(\.isBuiltIn)
    }

    var userPresets: [PhotoPreset] {
        presets.filter { !$0.isBuiltIn }
    }

    func selectTab(_ tab: EditorTab) {
        selectedTab = tab
        switch tab {
        case .adjust:
            selectedCategory = .light
        case .advanced:
            selectedCategory = .color
        case .filters, .background, .crop:
            break
        }
    }

    func toggleHistogram() {
        showHistogram.toggle()
        if showHistogram {
            schedulePreviewRender()
        }
    }

    func loadImage(from data: Data) {
        isLoadingPhoto = true
        renderTask?.cancel()
        upscaleTask?.cancel()
        skinMaskTask?.cancel()
        thumbnailTask?.cancel()

        let engine = self.engine
        let shouldComputeHistogram = self.showHistogram
        Task.detached(priority: .userInitiated) {
            guard let sourceCI = engine.makeSourceCIImage(from: data) else {
                await MainActor.run {
                    self.isLoadingPhoto = false
                    self.showBanner("Không thể đọc định dạng ảnh này.", style: .error)
                }
                return
            }

            let proxyCI = engine.rasterizeProxyImage(from: sourceCI, maxDimension: 1400)
            let fastProxyCI = engine.rasterizeProxyImage(from: proxyCI, maxDimension: 768)
            let metadata = MetadataPreserver.extractMetadata(from: data)
            let initialPreview = engine.renderUIImage(from: proxyCI, parameters: .identity)
            let initialHist = shouldComputeHistogram ? engine.computeHistogram(from: proxyCI) : nil

            await MainActor.run {
                self.baseOriginalCIImage = sourceCI
                self.aiUpscaledCIImage = nil
                self.aiUpscaledSize = nil
                self.aiResultSummary = ""
                self.isRunningAIUpscale = false
                self.aiUpscaleProgress = 0.0
                self.aiUpscaleStatusText = ""
                self.originalImageSize = sourceCI.extent.size
                self.proxyCIImage = proxyCI
                self.interactiveProxyCIImage = fastProxyCI
                self.baseComparisonProxyCIImage = proxyCI
                self.liveDisplayCIImage = proxyCI
                self.isInteractivelyEditing = false
                self.activeHUDLabel = nil
                self.proxySubjectMask = nil
                self.proxySkinProtectionMask = nil
                self.isPreparingSkinMasks = false
                self.detectedFaceCountForBeauty = 0
                self.maskErrorMessage = nil
                self.isGeneratingMask = false
                self.originalMetadata = metadata
                self.parameters = .identity
                self.activePresetID = nil
                self.activePresetBaseParameters = nil
                self.presetIntensity = 1.0
                self.presetThumbnails.removeAll()
                self.undoStack.removeAll()
                self.redoStack.removeAll()
                self.pendingUndoSnapshot = nil
                self.originalPreviewUIImage = initialPreview
                self.renderedPreviewUIImage = initialPreview
                self.histogramData = initialHist
                self.isLoadingPhoto = false
                self.generatePresetThumbnails()
            }
        }
    }

    func closeCurrentImage() {
        renderTask?.cancel()
        histogramTask?.cancel()
        upscaleTask?.cancel()
        skinMaskTask?.cancel()
        thumbnailTask?.cancel()

        baseOriginalCIImage = nil
        aiUpscaledCIImage = nil
        aiUpscaledSize = nil
        aiResultSummary = ""
        proxyCIImage = nil
        interactiveProxyCIImage = nil
        baseComparisonProxyCIImage = nil
        liveDisplayCIImage = nil
        proxySubjectMask = nil
        proxySkinProtectionMask = nil
        isPreparingSkinMasks = false
        detectedFaceCountForBeauty = 0
        originalMetadata = nil
        originalImageSize = nil
        originalPreviewUIImage = nil
        renderedPreviewUIImage = nil
        histogramData = nil
        parameters = .identity
        activePresetID = nil
        activePresetBaseParameters = nil
        presetIntensity = 1.0
        presetThumbnails.removeAll()
        undoStack.removeAll()
        redoStack.removeAll()
        pendingUndoSnapshot = nil
        isComparingOriginal = false
        isInteractivelyEditing = false
        activeHUDLabel = nil
        isLoadingPhoto = false
        isGeneratingMask = false
        maskErrorMessage = nil
        isRunningAIUpscale = false
        aiUpscaleProgress = 0.0
        aiUpscaleStatusText = ""
    }

    func beginSliderEditing() {
        isInteractivelyEditing = true
        if pendingUndoSnapshot == nil {
            pendingUndoSnapshot = parameters
        }
    }

    func updateParameter(_ value: Double, for control: AdjustmentControl) {
        parameters.setValue(value, for: control)
        activePresetID = nil
        let scaled = Int((parameters.value(for: control) * 100).rounded())
        let signed = scaled > 0 ? "+\(scaled)" : "\(scaled)"
        activeHUDLabel = scaled == 0 ? control.title.uppercased() : "\(control.title.uppercased()) \(signed)"
        schedulePreviewRender()
    }

    func endSliderEditing() {
        isInteractivelyEditing = false
        activeHUDLabel = nil
        schedulePreviewRender()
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
        activePresetID = nil
        schedulePreviewRender()
    }

    func resetAll() {
        guard !parameters.isIdentity else { return }
        pushUndoState(parameters)
        parameters = .identity
        activePresetID = nil
        activePresetBaseParameters = nil
        presetIntensity = 1.0
        schedulePreviewRender()
        showBanner("Đã đặt lại toàn bộ thông số.", style: .info)
    }

    func applyAutoEnhance() {
        guard let proxyCIImage else { return }
        pushUndoState(parameters)
        var suggested = engine.autoEnhanceParameters(for: proxyCIImage)
        suggested.crop = parameters.crop
        suggested.background = parameters.background
        suggested.skin = parameters.skin
        parameters = suggested
        activePresetID = nil
        schedulePreviewRender()
        showBanner("Đã cân bằng tự động ánh sáng và màu sắc.", style: .info)
    }

    // MARK: - AI Super-Resolution (Real-ESRGAN CoreML)

    func runAIUpscale(factor: AIUpscaleFactor? = nil) {
        guard let sourceCI = baseOriginalCIImage, !isRunningAIUpscale else { return }
        let targetFactor = factor ?? selectedUpscaleFactor
        selectedUpscaleFactor = targetFactor
        isRunningAIUpscale = true
        aiUpscaleProgress = 0.0
        aiUpscaleStatusText = "Đang khởi tạo mô hình AI..."

        let engine = self.engine
        let currentCrop = self.parameters.crop
        upscaleTask?.cancel()
        upscaleTask = Task.detached(priority: .userInitiated) {
            do {
                let upscaledCI = try NeuralUpscalerEngine.shared.upscale(
                    ciImage: sourceCI,
                    factor: targetFactor
                ) { completed, total in
                    let fraction = total > 0 ? Double(completed) / Double(total) : 0.0
                    let text = completed == 0
                        ? "Đang chuẩn bị \(total) vùng ảnh..."
                        : "Đang tái tạo điểm ảnh (\(completed)/\(total))..."
                    Task { @MainActor in
                        self.aiUpscaleProgress = fraction
                        self.aiUpscaleStatusText = text
                    }
                }

                if Task.isCancelled { return }
                let newProxy = engine.rasterizeProxyImage(from: upscaledCI, maxDimension: 1800)
                let fastProxy = engine.rasterizeProxyImage(from: newProxy, maxDimension: 768)
                let baseComparisonProxy = engine.rasterizeProxyImage(from: sourceCI, maxDimension: 1400)
                let croppedBasePreview = engine.renderUIImage(
                    from: engine.applyCropTransform(currentCrop, to: baseComparisonProxy),
                    parameters: .identity
                )

                let newSize = upscaledCI.extent.size
                await MainActor.run {
                    self.aiUpscaledCIImage = upscaledCI
                    self.aiUpscaledSize = newSize
                    self.aiResultSummary = "Real-ESRGAN \(targetFactor.shortTitle): \(Int(newSize.width.rounded())) x \(Int(newSize.height.rounded())) px"
                    self.proxyCIImage = newProxy
                    self.interactiveProxyCIImage = fastProxy
                    self.baseComparisonProxyCIImage = baseComparisonProxy
                    self.proxySubjectMask = nil
                    self.proxySkinProtectionMask = nil
                    self.detectedFaceCountForBeauty = 0
                    self.originalPreviewUIImage = croppedBasePreview
                    self.isRunningAIUpscale = false
                    self.aiUpscaleProgress = 1.0
                    self.aiUpscaleStatusText = ""
                    self.schedulePreviewRender()
                    if self.parameters.background.isActive {
                        self.generateProxySubjectMask()
                    }
                    if self.parameters.skin.isActive {
                        self.prepareSkinMasksIfNeeded()
                    }
                    let w = Int(newSize.width.rounded())
                    let h = Int(newSize.height.rounded())
                    self.showBanner("Đã tái tạo ảnh bằng AI (\(targetFactor.shortTitle)): \(w) x \(h) px.", style: .success)
                }
            } catch is CancellationError {
                await MainActor.run {
                    self.isRunningAIUpscale = false
                    self.aiUpscaleProgress = 0.0
                    self.aiUpscaleStatusText = ""
                }
            } catch {
                await MainActor.run {
                    self.isRunningAIUpscale = false
                    self.aiUpscaleProgress = 0.0
                    self.aiUpscaleStatusText = ""
                    self.showBanner(error.localizedDescription, style: .error)
                }
            }
        }
    }

    func cancelAIUpscale() {
        upscaleTask?.cancel()
        upscaleTask = nil
        isRunningAIUpscale = false
        aiUpscaleProgress = 0.0
        aiUpscaleStatusText = ""
        showBanner("Đã hủy xử lý AI.", style: .info)
    }

    func revertAIUpscale() {
        guard let sourceCI = baseOriginalCIImage, aiUpscaledCIImage != nil else { return }
        aiUpscaledCIImage = nil
        aiUpscaledSize = nil
        aiResultSummary = ""
        let rasterized = engine.rasterizeProxyImage(from: sourceCI, maxDimension: 1400)
        proxyCIImage = rasterized
        interactiveProxyCIImage = engine.rasterizeProxyImage(from: rasterized, maxDimension: 768)
        baseComparisonProxyCIImage = rasterized
        proxySubjectMask = nil
        proxySkinProtectionMask = nil
        detectedFaceCountForBeauty = 0
        schedulePreviewRender()
        if parameters.background.isActive {
            generateProxySubjectMask()
        }
        if parameters.skin.isActive {
            prepareSkinMasksIfNeeded()
        }
        showBanner("Đã hoàn nguyên về độ phân giải gốc.", style: .info)
    }

    // MARK: - AI Face Restoration (GFPGAN CoreML) & Cloud AI (Google Gemini)

    func refreshGFPGANStatus() {
        let manager = GFPGANModelManager.shared
        isGFPGANInstalled = manager.isModelInstalled
        gfpganDiskSizeMB = Int(manager.installedDiskSizeBytes / 1_048_576)
    }

    func downloadGFPGANModel() {
        guard !isDownloadingGFPGAN else { return }
        isDownloadingGFPGAN = true
        gfpganDownloadProgress = 0.0
        gfpganDownloadStatus = "Đang chuẩn bị tải mô hình GFPGAN..."

        gfpganDownloadTask?.cancel()
        gfpganDownloadTask = Task.detached(priority: .userInitiated) {
            do {
                try await GFPGANModelManager.shared.downloadAndInstall { fraction, text in
                    Task { @MainActor in
                        self.gfpganDownloadProgress = fraction
                        self.gfpganDownloadStatus = text
                    }
                }
                await MainActor.run {
                    self.isDownloadingGFPGAN = false
                    self.gfpganDownloadProgress = 1.0
                    self.gfpganDownloadStatus = ""
                    self.refreshGFPGANStatus()
                    self.showBanner("Đã cài đặt mô hình phục hồi khuôn mặt GFPGAN.", style: .success)
                }
            } catch {
                let wasCancelled: Bool
                if error is CancellationError {
                    wasCancelled = true
                } else if let faceError = error as? FaceRestorationError, case .cancelled = faceError {
                    wasCancelled = true
                } else {
                    wasCancelled = false
                }
                await MainActor.run {
                    self.isDownloadingGFPGAN = false
                    self.gfpganDownloadProgress = 0.0
                    self.gfpganDownloadStatus = ""
                    self.refreshGFPGANStatus()
                    if wasCancelled {
                        self.showBanner("Đã hủy tải mô hình GFPGAN.", style: .info)
                    } else {
                        self.showBanner(error.localizedDescription, style: .error)
                    }
                }
            }
        }
    }

    func cancelGFPGANDownload() {
        gfpganDownloadTask?.cancel()
    }

    func deleteGFPGANModel() {
        do {
            try GFPGANModelManager.shared.deleteInstalledModel()
            refreshGFPGANStatus()
            showBanner("Đã xóa mô hình GFPGAN khỏi thiết bị.", style: .info)
        } catch {
            refreshGFPGANStatus()
            showBanner(error.localizedDescription, style: .error)
        }
    }

    func runFaceRestoration() {
        guard let sourceCI = baseOriginalCIImage, !isRunningAIUpscale else { return }
        guard GFPGANModelManager.shared.isModelInstalled else {
            refreshGFPGANStatus()
            showBanner(FaceRestorationError.modelNotDownloaded.localizedDescription, style: .error)
            return
        }

        let combine = combineFaceWithUpscale
        let strength = faceRestoreStrength
        isRunningAIUpscale = true
        aiUpscaleProgress = 0.0
        aiUpscaleStatusText = "Đang khởi tạo mô hình AI..."

        let engine = self.engine
        let currentCrop = self.parameters.crop
        upscaleTask?.cancel()
        upscaleTask = Task.detached(priority: .userInitiated) {
            do {
                var working = sourceCI
                if combine {
                    working = try NeuralUpscalerEngine.shared.upscale(
                        ciImage: sourceCI,
                        factor: .x2
                    ) { completed, total in
                        let fraction = total > 0 ? Double(completed) / Double(total) : 0.0
                        Task { @MainActor in
                            self.aiUpscaleProgress = fraction * 0.65
                            self.aiUpscaleStatusText = "Đang tăng độ phân giải (\(completed)/\(total))..."
                        }
                    }
                }

                if Task.isCancelled { return }
                await MainActor.run {
                    self.aiUpscaleStatusText = "Đang dò và phục hồi khuôn mặt..."
                }

                var finalCI = working
                var faceCount = 0
                do {
                    let result = try FaceRestorationEngine.shared.restoreFaces(
                        in: working,
                        strength: strength
                    ) { completed, total in
                        let base = combine ? 0.65 : 0.0
                        let span = combine ? 0.35 : 1.0
                        let fraction = total > 0 ? Double(completed) / Double(total) : 0.0
                        Task { @MainActor in
                            self.aiUpscaleProgress = base + fraction * span
                            self.aiUpscaleStatusText = "Đang phục hồi khuôn mặt (\(completed)/\(total))..."
                        }
                    }
                    finalCI = result.image
                    faceCount = result.restoredFaceCount
                } catch FaceRestorationError.noFacesDetected {
                    if !combine {
                        throw FaceRestorationError.noFacesDetected
                    }
                }

                if Task.isCancelled { return }
                let previews = Self.buildAIResultPreviews(
                    engine: engine,
                    resultCI: finalCI,
                    sourceCI: sourceCI,
                    crop: currentCrop
                )
                let newSize = finalCI.extent.size
                let sizeText = "\(Int(newSize.width.rounded())) x \(Int(newSize.height.rounded())) px"
                let summary: String
                let banner: String
                if faceCount > 0 {
                    summary = combine
                        ? "Phục hồi \(faceCount) khuôn mặt + Real-ESRGAN 2x: \(sizeText)"
                        : "Phục hồi \(faceCount) khuôn mặt (GFPGAN): \(sizeText)"
                    banner = "Đã phục hồi \(faceCount) khuôn mặt bằng AI."
                } else {
                    summary = "Real-ESRGAN 2x: \(sizeText)"
                    banner = "Đã tăng nét 2x (không phát hiện khuôn mặt trong ảnh)."
                }

                await MainActor.run {
                    self.commitAIResult(
                        resultCI: finalCI,
                        previews: previews,
                        summary: summary,
                        banner: banner
                    )
                }
            } catch {
                await MainActor.run {
                    self.finishAIFailure(error)
                }
            }
        }
    }

    func refreshGeminiAPIKeyStatus() {
        if let token = KeychainTokenStore.shared.loadToken() {
            hasGeminiAPIKey = true
            maskedGeminiAPIKey = KeychainTokenStore.maskToken(token)
        } else {
            hasGeminiAPIKey = false
            maskedGeminiAPIKey = ""
        }
    }

    func saveGeminiAPIKey(_ token: String) {
        guard KeychainTokenStore.isPlausibleToken(token) else {
            showBanner("Khóa API không hợp lệ. Hãy dán lại khóa từ Google AI Studio.", style: .error)
            return
        }
        do {
            try KeychainTokenStore.shared.saveToken(token)
            refreshGeminiAPIKeyStatus()
            showBanner("Đã lưu khóa API Google Gemini vào Keychain.", style: .success)
            loadGeminiModels(force: true)
        } catch {
            showBanner(error.localizedDescription, style: .error)
        }
    }

    func clearGeminiAPIKey() {
        geminiModelsTask?.cancel()
        KeychainTokenStore.shared.deleteToken()
        availableGeminiModels = []
        geminiModelsError = nil
        isLoadingGeminiModels = false
        selectedGeminiModelID = ""
        UserDefaults.standard.removeObject(forKey: "QuickPhotos.selectedGeminiModelID")
        refreshGeminiAPIKeyStatus()
        showBanner("Đã xóa khóa API Google Gemini.", style: .info)
    }

    func selectGeminiModel(_ model: GeminiModelInfo) {
        selectedGeminiModelID = model.id
        UserDefaults.standard.set(model.id, forKey: "QuickPhotos.selectedGeminiModelID")
    }

    func loadGeminiModels(force: Bool = false) {
        guard let apiKey = KeychainTokenStore.shared.loadToken(), !apiKey.isEmpty else {
            availableGeminiModels = []
            geminiModelsError = nil
            isLoadingGeminiModels = false
            return
        }
        if isLoadingGeminiModels && !force {
            return
        }
        if !force && !availableGeminiModels.isEmpty {
            return
        }

        isLoadingGeminiModels = true
        geminiModelsError = nil
        geminiModelsTask?.cancel()
        geminiModelsTask = Task.detached(priority: .userInitiated) {
            do {
                let models = try await GeminiCloudEngine.shared.fetchAvailableModels(apiKey: apiKey)
                if Task.isCancelled { return }
                await MainActor.run {
                    self.availableGeminiModels = models
                    self.isLoadingGeminiModels = false
                    self.geminiModelsError = models.isEmpty
                        ? "Không tìm thấy mô hình tạo nội dung nào trên tài khoản này."
                        : nil
                    if !models.contains(where: { $0.id == self.selectedGeminiModelID }) {
                        if let preferred = self.displayedGeminiModels.first ?? models.first {
                            self.selectGeminiModel(preferred)
                        }
                    }
                }
            } catch {
                if error is CancellationError { return }
                await MainActor.run {
                    self.isLoadingGeminiModels = false
                    self.geminiModelsError = error.localizedDescription
                }
            }
        }
    }

    func runCloudAIRestore() {
        guard let sourceCI = baseOriginalCIImage, !isRunningAIUpscale else { return }
        guard let apiKey = KeychainTokenStore.shared.loadToken(), !apiKey.isEmpty else {
            refreshGeminiAPIKeyStatus()
            showBanner(GeminiCloudError.missingAPIKey.localizedDescription, style: .error)
            return
        }
        guard let selectedModel = selectedGeminiModel else {
            showBanner("Hãy tải và chọn một mô hình Gemini trước khi chạy.", style: .error)
            return
        }

        let options = GeminiRestoreOptions(
            model: selectedModel,
            fidelity: cloudFidelity,
            imageSize: geminiImageSize
        )
        isRunningAIUpscale = true
        aiUpscaleProgress = 0.0
        aiUpscaleStatusText = "Đang kết nối Google Gemini..."

        let engine = self.engine
        let currentCrop = self.parameters.crop
        upscaleTask?.cancel()
        upscaleTask = Task.detached(priority: .userInitiated) {
            do {
                let resultCI = try await GeminiCloudEngine.shared.restore(
                    ciImage: sourceCI,
                    options: options,
                    apiKey: apiKey
                ) { fraction, text in
                    Task { @MainActor in
                        self.aiUpscaleProgress = fraction
                        self.aiUpscaleStatusText = text
                    }
                }

                if Task.isCancelled { return }
                let previews = Self.buildAIResultPreviews(
                    engine: engine,
                    resultCI: resultCI,
                    sourceCI: sourceCI,
                    crop: currentCrop
                )
                let newSize = resultCI.extent.size
                let sizeText = "\(Int(newSize.width.rounded())) x \(Int(newSize.height.rounded())) px"
                await MainActor.run {
                    self.commitAIResult(
                        resultCI: resultCI,
                        previews: previews,
                        summary: "Google Gemini (\(options.model.shortTitle)): \(sizeText)",
                        banner: "Đã phục hồi ảnh bằng Google Gemini: \(sizeText)."
                    )
                }
            } catch {
                await MainActor.run {
                    self.finishAIFailure(error)
                }
            }
        }
    }

    nonisolated private static func buildAIResultPreviews(
        engine: PhotoEditorEngine,
        resultCI: CIImage,
        sourceCI: CIImage,
        crop: CropTransform
    ) -> (proxy: CIImage, fastProxy: CIImage, baseProxy: CIImage, basePreview: UIImage?) {
        let newProxy = engine.rasterizeProxyImage(from: resultCI, maxDimension: 1800)
        let fastProxy = engine.rasterizeProxyImage(from: newProxy, maxDimension: 768)
        let baseComparisonProxy = engine.rasterizeProxyImage(from: sourceCI, maxDimension: 1400)
        let croppedBasePreview = engine.renderUIImage(
            from: engine.applyCropTransform(crop, to: baseComparisonProxy),
            parameters: .identity
        )
        return (newProxy, fastProxy, baseComparisonProxy, croppedBasePreview)
    }

    private func commitAIResult(
        resultCI: CIImage,
        previews: (proxy: CIImage, fastProxy: CIImage, baseProxy: CIImage, basePreview: UIImage?),
        summary: String,
        banner: String
    ) {
        aiUpscaledCIImage = resultCI
        aiUpscaledSize = resultCI.extent.size
        aiResultSummary = summary
        proxyCIImage = previews.proxy
        interactiveProxyCIImage = previews.fastProxy
        baseComparisonProxyCIImage = previews.baseProxy
        proxySubjectMask = nil
        proxySkinProtectionMask = nil
        detectedFaceCountForBeauty = 0
        originalPreviewUIImage = previews.basePreview
        isRunningAIUpscale = false
        aiUpscaleProgress = 1.0
        aiUpscaleStatusText = ""
        schedulePreviewRender()
        if parameters.background.isActive {
            generateProxySubjectMask()
        }
        if parameters.skin.isActive {
            prepareSkinMasksIfNeeded()
        }
        showBanner(banner, style: .success)
    }

    private func finishAIFailure(_ error: Error) {
        isRunningAIUpscale = false
        aiUpscaleProgress = 0.0
        aiUpscaleStatusText = ""

        let wasCancelled: Bool
        if error is CancellationError {
            wasCancelled = true
        } else if let faceError = error as? FaceRestorationError, case .cancelled = faceError {
            wasCancelled = true
        } else if let cloudError = error as? GeminiCloudError, case .cancelled = cloudError {
            wasCancelled = true
        } else if let upscaleError = error as? NeuralUpscalerError, case .cancelled = upscaleError {
            wasCancelled = true
        } else {
            wasCancelled = false
        }
        if !wasCancelled {
            showBanner(error.localizedDescription, style: .error)
        }
    }

    // MARK: - Copy / Paste & Batch Apply

    func copyCurrentEdits() {
        var snapshot = parameters
        snapshot.crop = .identity
        guard !snapshot.isIdentity else {
            showBanner("Chưa có bộ lọc hoặc chỉnh sửa nào để sao chép.", style: .info)
            return
        }
        copiedParameters = snapshot
        if let encoded = try? JSONEncoder().encode(snapshot) {
            UserDefaults.standard.set(encoded, forKey: Self.copiedParametersKey)
        }
        showBanner("Đã sao chép bộ lọc chỉnh sửa.", style: .success)
    }

    func pasteCopiedEdits() {
        guard hasImage, let copied = copiedParameters else { return }
        pushUndoState(parameters)
        var next = copied
        next.crop = parameters.crop
        parameters = next
        activePresetID = nil
        activePresetBaseParameters = nil
        presetIntensity = 1.0
        if parameters.background.isActive && proxySubjectMask == nil {
            generateProxySubjectMask()
        } else {
            schedulePreviewRender()
        }
        if parameters.skin.isActive {
            prepareSkinMasksIfNeeded()
        }
        showBanner("Đã dán bộ lọc vào ảnh hiện tại.", style: .success)
    }

    func handleBatchCompleted(_ result: BatchProcessResult) {
        if result.wasCancelled {
            showBanner("Đã hủy giữa chừng. Đã lưu \(result.succeeded)/\(result.total) ảnh.", style: .info)
        } else if result.failed > 0 {
            showBanner("Đã lưu \(result.succeeded)/\(result.total) ảnh (\(result.failed) lỗi).", style: .info)
        } else {
            showBanner("Đã áp dụng bộ lọc cho \(result.succeeded)/\(result.total) ảnh.", style: .success)
        }
    }

    func undo() {
        guard let previous = undoStack.popLast() else { return }
        redoStack.append(parameters)
        parameters = previous
        activePresetID = nil
        if parameters.skin.isActive {
            prepareSkinMasksIfNeeded()
        }
        schedulePreviewRender()
    }

    func redo() {
        guard let next = redoStack.popLast() else { return }
        undoStack.append(parameters)
        parameters = next
        activePresetID = nil
        if parameters.skin.isActive {
            prepareSkinMasksIfNeeded()
        }
        schedulePreviewRender()
    }

    // MARK: - Preset

    func applyPreset(_ preset: PhotoPreset) {
        pushUndoState(parameters)
        activePresetID = preset.id
        activePresetBaseParameters = preset.parameters
        presetIntensity = 1.0

        var next = preset.parameters
        next.crop = parameters.crop
        parameters = next
        if parameters.skin.isActive {
            prepareSkinMasksIfNeeded()
        }
        schedulePreviewRender()
    }

    func beginPresetIntensityEditing() {
        isInteractivelyEditing = true
        if pendingUndoSnapshot == nil {
            pendingUndoSnapshot = parameters
        }
    }

    func updatePresetIntensity(_ intensity: Double) {
        presetIntensity = min(max(intensity, 0.0), 1.0)
        guard let base = activePresetBaseParameters else { return }
        var interpolated = base.interpolated(amount: presetIntensity)
        interpolated.crop = parameters.crop
        parameters = interpolated
        let pct = Int((presetIntensity * 100).rounded())
        activeHUDLabel = "CƯỜNG ĐỘ BỘ LỌC \(pct)%"
        schedulePreviewRender()
    }

    func endPresetIntensityEditing() {
        isInteractivelyEditing = false
        activeHUDLabel = nil
        schedulePreviewRender()
        guard let snapshot = pendingUndoSnapshot else { return }
        pendingUndoSnapshot = nil
        guard snapshot != parameters else { return }
        pushUndoState(snapshot)
    }

    func saveCurrentAsPreset(name: String) {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        let created = presetStore.saveUserPreset(name: trimmed, parameters: parameters)
        presets = presetStore.loadAllPresets()
        activePresetID = created.id
        activePresetBaseParameters = created.parameters
        presetIntensity = 1.0
        generateThumbnail(for: created)
        autoBackupIfNeeded()
        showBanner("Đã lưu cài đặt sẵn \"\(created.name)\".", style: .success)
    }

    func saveAnalyzedPreset(name: String, parameters extracted: EditParameters, applyImmediately: Bool) {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        let created = presetStore.saveUserPreset(name: trimmed, parameters: extracted)
        presets = presetStore.loadAllPresets()
        generateThumbnail(for: created)
        autoBackupIfNeeded()
        if applyImmediately && hasImage {
            applyPreset(created)
            showBanner("Đã lưu và áp dụng bộ lọc \"\(created.name)\".", style: .success)
        } else {
            showBanner("Đã lưu bộ lọc \"\(created.name)\" vào Preset tự lưu.", style: .success)
        }
    }

    func deletePreset(_ preset: PhotoPreset) {
        guard !preset.isBuiltIn else { return }
        presetStore.deleteUserPreset(id: preset.id)
        presets = presetStore.loadAllPresets()
        presetThumbnails.removeValue(forKey: preset.id)
        if activePresetID == preset.id {
            activePresetID = nil
            activePresetBaseParameters = nil
        }
        autoBackupIfNeeded()
        showBanner("Đã xóa cài đặt sẵn \"\(preset.name)\".", style: .info)
    }

    // MARK: - Preset Backup & Drive Sync

    func refreshBackupStatus() {
        let manager = PresetBackupManager.shared
        isBackupFolderLinked = manager.isFolderLinked
        backupFolderName = manager.linkedFolderName
        lastBackupDate = manager.lastSyncDate
    }

    func linkBackupFolder(_ url: URL) throws {
        try PresetBackupManager.shared.linkFolder(url)
        refreshBackupStatus()
    }

    func unlinkBackupFolder() {
        PresetBackupManager.shared.unlinkFolder()
        refreshBackupStatus()
    }

    func backupPresetsToDrive() throws {
        let userOnly = presetStore.loadUserPresets()
        _ = try PresetBackupManager.shared.backupNow(presets: userOnly)
        refreshBackupStatus()
        showBanner("Đã sao lưu \(userOnly.count) preset lên thư mục Drive.", style: .success)
    }

    func restorePresetsFromLinkedDrive() throws -> PresetMergeResult {
        let incoming = try PresetBackupManager.shared.restoreFromLinkedFolder()
        let merge = applyRestoredPresets(incoming)
        refreshBackupStatus()
        return merge
    }

    func restorePresetsFromPickedDriveFolder(_ url: URL) throws -> PresetMergeResult {
        let incoming = try PresetBackupManager.shared.restoreFromPickedFolder(url, linkAfterRestore: true)
        let merge = applyRestoredPresets(incoming)
        refreshBackupStatus()
        return merge
    }

    func importPresetsFromJSONFile(_ url: URL) throws -> PresetMergeResult {
        let incoming = try PresetBackupManager.shared.readPresets(fromPickedJSONFile: url)
        return applyRestoredPresets(incoming)
    }

    func makeBackupDocument() throws -> PresetBackupDocument {
        let userOnly = presetStore.loadUserPresets()
        return try PresetBackupManager.shared.makeBackupDocument(presets: userOnly)
    }

    private func applyRestoredPresets(_ incoming: [PhotoPreset]) -> PresetMergeResult {
        let merge = presetStore.mergeUserPresets(incoming)
        presets = presetStore.loadAllPresets()
        if merge.importedCount > 0 {
            if hasImage {
                generatePresetThumbnails()
            }
            showBanner("Đã khôi phục \(merge.importedCount) bộ lọc vào Preset tự lưu.", style: .success)
        } else {
            showBanner("Các bộ lọc đã đồng bộ sẵn trên máy.", style: .info)
        }
        return merge
    }

    private func autoBackupIfNeeded() {
        let manager = PresetBackupManager.shared
        guard manager.autoBackupEnabled && manager.isFolderLinked else { return }
        let userOnly = presetStore.loadUserPresets()
        if (try? manager.backupNow(presets: userOnly)) != nil {
            refreshBackupStatus()
        }
    }

    // MARK: - HSL & Color Grading

    func updateHSL(channel: HSLColorChannel, hue: Double? = nil, saturation: Double? = nil, luminance: Double? = nil) {
        var current = parameters.hslMix[channel]
        if let hue { current.hue = hue }
        if let saturation { current.saturation = saturation }
        if let luminance { current.luminance = luminance }
        parameters.hslMix[channel] = current
        activePresetID = nil
        schedulePreviewRender()
    }

    func resetHSLChannel(_ channel: HSLColorChannel) {
        guard !parameters.hslMix[channel].isIdentity else { return }
        pushUndoState(parameters)
        parameters.hslMix[channel] = .identity
        activePresetID = nil
        schedulePreviewRender()
    }

    func updateColorGrading(_ update: (inout ColorGradingParameters) -> Void) {
        update(&parameters.colorGrading)
        activePresetID = nil
        schedulePreviewRender()
    }

    func resetColorGrading() {
        guard !parameters.colorGrading.isIdentity else { return }
        pushUndoState(parameters)
        parameters.colorGrading = .identity
        activePresetID = nil
        schedulePreviewRender()
    }

    // MARK: - Crop & Transform

    func setAspectRatio(_ ratio: CropAspectRatio) {
        guard parameters.crop.aspectRatio != ratio else { return }
        pushUndoState(parameters)
        parameters.crop.aspectRatio = ratio
        schedulePreviewRender()
    }

    func rotateLeft() {
        pushUndoState(parameters)
        parameters.crop.quarterTurns = (parameters.crop.quarterTurns + 3) % 4
        schedulePreviewRender()
    }

    func rotateRight() {
        pushUndoState(parameters)
        parameters.crop.quarterTurns = (parameters.crop.quarterTurns + 1) % 4
        schedulePreviewRender()
    }

    func toggleFlipHorizontal() {
        pushUndoState(parameters)
        parameters.crop.flipHorizontal.toggle()
        schedulePreviewRender()
    }

    func toggleFlipVertical() {
        pushUndoState(parameters)
        parameters.crop.flipVertical.toggle()
        schedulePreviewRender()
    }

    func updateStraighten(_ degrees: Double) {
        parameters.crop.straightenDegrees = min(max(degrees, -45.0), 45.0)
        schedulePreviewRender()
    }

    func resetCrop() {
        guard !parameters.crop.isIdentity else { return }
        pushUndoState(parameters)
        parameters.crop = .identity
        schedulePreviewRender()
    }

    // MARK: - Background & Subject Isolation

    func setBackgroundMode(_ mode: BackgroundMode) {
        guard parameters.background.mode != mode else { return }
        pushUndoState(parameters)
        parameters.background.mode = mode
        maskErrorMessage = nil

        if mode == .original {
            schedulePreviewRender()
            return
        }

        if proxySubjectMask != nil {
            schedulePreviewRender()
        } else {
            generateProxySubjectMask()
        }
    }

    func updateBackground(_ updater: (inout BackgroundEditParameters) -> Void) {
        updater(&parameters.background)
        if parameters.background.isActive && proxySubjectMask == nil && !isGeneratingMask {
            generateProxySubjectMask()
        } else {
            schedulePreviewRender()
        }
    }

    func resetBackground() {
        guard parameters.background.isActive else { return }
        pushUndoState(parameters)
        parameters.background = .identity
        maskErrorMessage = nil
        schedulePreviewRender()
    }

    private func generateProxySubjectMask() {
        guard let proxyCIImage, !isGeneratingMask else { return }
        isGeneratingMask = true
        maskErrorMessage = nil

        Task.detached(priority: .userInitiated) {
            do {
                let mask = try SubjectMaskGenerator.generateMask(for: proxyCIImage)
                await MainActor.run {
                    self.proxySubjectMask = mask
                    self.isGeneratingMask = false
                    self.schedulePreviewRender()
                }
            } catch {
                await MainActor.run {
                    self.isGeneratingMask = false
                    self.parameters.background.mode = .original
                    self.maskErrorMessage = error.localizedDescription
                    self.showBanner(error.localizedDescription, style: .error)
                    self.schedulePreviewRender()
                }
            }
        }
    }

    // MARK: - Skin Retouch (Beauty)

    func prepareSkinMasksIfNeeded() {
        guard let proxyCI = proxyCIImage else { return }
        let needsSubject = (proxySubjectMask == nil)
        let needsProtection = (proxySkinProtectionMask == nil)
        guard (needsSubject || needsProtection), !isPreparingSkinMasks else { return }

        isPreparingSkinMasks = true
        skinMaskTask?.cancel()
        skinMaskTask = Task.detached(priority: .userInitiated) {
            var generatedSubject: CIImage?
            if needsSubject {
                generatedSubject = try? SubjectMaskGenerator.generateMask(for: proxyCI)
            }
            if Task.isCancelled { return }

            var generatedProtection: CIImage?
            var faceCount = 0
            if needsProtection {
                let result = SkinRetouchMaskBuilder.generateFeatureProtectionMaskWithCount(for: proxyCI)
                generatedProtection = result.mask
                faceCount = result.faceCount
            }
            if Task.isCancelled { return }

            await MainActor.run {
                if Task.isCancelled { return }
                if let generatedSubject, self.proxySubjectMask == nil {
                    self.proxySubjectMask = generatedSubject
                }
                if needsProtection {
                    if let generatedProtection {
                        self.proxySkinProtectionMask = generatedProtection
                    }
                    self.detectedFaceCountForBeauty = faceCount
                }
                self.isPreparingSkinMasks = false
                self.schedulePreviewRender()
            }
        }
    }

    func updateSkinRetouch(
        _ updater: (inout SkinRetouchParameters) -> Void,
        hudTitle: String? = nil,
        hudValue: Double? = nil
    ) {
        updater(&parameters.skin)
        activePresetID = nil
        if let hudTitle, let hudValue {
            let scaled = Int((hudValue * 100).rounded())
            activeHUDLabel = scaled == 0 ? hudTitle : "\(hudTitle) \(scaled)"
        }
        if parameters.skin.isActive && (proxySubjectMask == nil || (parameters.skin.protectEyesAndLips && proxySkinProtectionMask == nil)) {
            prepareSkinMasksIfNeeded()
        }
        schedulePreviewRender()
    }

    func toggleSkinProtectEyesAndLips(_ enabled: Bool) {
        guard parameters.skin.protectEyesAndLips != enabled else { return }
        pushUndoState(parameters)
        parameters.skin.protectEyesAndLips = enabled
        activePresetID = nil
        if enabled && proxySkinProtectionMask == nil {
            prepareSkinMasksIfNeeded()
        }
        schedulePreviewRender()
    }

    func resetSkinRetouch() {
        guard parameters.skin.isActive else { return }
        pushUndoState(parameters)
        parameters.skin = .identity
        activePresetID = nil
        schedulePreviewRender()
    }

    // MARK: - Save

    func saveEditedPhoto() {
        guard let exportSourceCI = activeOriginalCIImage, !isExporting else { return }
        isExporting = true

        let currentParameters = parameters
        let metadata = originalMetadata
        let format = exportFormat
        let quality = exportQuality
        let engine = self.engine
        let fallbackMask = self.proxySubjectMask
        let fallbackSkinProtectionMask = self.proxySkinProtectionMask

        Task {
            do {
                let encoded = await Task.detached(priority: .userInitiated) {
                    var exportMask: CIImage?
                    if currentParameters.background.isActive || currentParameters.skin.isActive {
                        exportMask = (try? SubjectMaskGenerator.generateMask(for: exportSourceCI)) ?? fallbackMask
                    }
                    var exportSkinProtectionMask: CIImage?
                    if currentParameters.skin.isActive && currentParameters.skin.protectEyesAndLips {
                        exportSkinProtectionMask = SkinRetouchMaskBuilder.generateFeatureProtectionMask(for: exportSourceCI)
                            ?? fallbackSkinProtectionMask
                    }
                    return engine.exportImageData(
                        from: exportSourceCI,
                        parameters: currentParameters,
                        originalMetadata: metadata,
                        format: format,
                        quality: quality,
                        subjectMask: exportMask,
                        skinProtectionMask: exportSkinProtectionMask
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
        guard let fullProxy = proxyCIImage else { return }
        let fastDraft = isInteractivelyEditing
        let sourceCI = (fastDraft ? interactiveProxyCIImage : fullProxy) ?? fullProxy
        let currentParameters = parameters
        let engine = self.engine
        let shouldComputeHistogram = self.showHistogram
        let mask = self.proxySubjectMask
        let skinProtectionMask = self.proxySkinProtectionMask

        // Cập nhật đồ thị Core Image trực tiếp cho Metal GPU (< 1ms, không giật khung hình).
        let liveProcessed = engine.apply(
            currentParameters,
            to: sourceCI,
            subjectMask: mask,
            skinProtectionMask: skinProtectionMask,
            fastDraft: fastDraft
        )
        self.liveDisplayCIImage = liveProcessed

        // Throttled histogram update
        let now = Date()
        if shouldComputeHistogram && (!fastDraft || now.timeIntervalSince(lastHistogramUpdate) >= 0.12) {
            lastHistogramUpdate = now
            let histInput = engine.apply(
                currentParameters,
                to: interactiveProxyCIImage ?? sourceCI,
                subjectMask: mask,
                skinProtectionMask: skinProtectionMask,
                fastDraft: true
            )
            histogramTask?.cancel()
            histogramTask = Task.detached(priority: .userInitiated) {
                if Task.isCancelled { return }
                let hist = engine.computeHistogram(from: histInput)
                if Task.isCancelled { return }
                await MainActor.run {
                    if !Task.isCancelled {
                        self.histogramData = hist
                    }
                }
            }
        }

        // Chỉ render UIImage fallback khi người dùng thả tay (không còn kéo thanh trượt).
        if fastDraft {
            renderTask?.cancel()
            return
        }

        let baseProxy = baseComparisonProxyCIImage ?? fullProxy
        renderTask?.cancel()
        renderTask = Task.detached(priority: .utility) {
            if Task.isCancelled { return }
            let rendered = engine.renderUIImage(
                from: fullProxy,
                parameters: currentParameters,
                subjectMask: mask,
                skinProtectionMask: skinProtectionMask
            )
            let basePreview = engine.renderUIImage(
                from: engine.applyCropTransform(currentParameters.crop, to: baseProxy),
                parameters: .identity
            )
            if Task.isCancelled { return }

            await MainActor.run {
                if !Task.isCancelled {
                    self.renderedPreviewUIImage = rendered
                    self.originalPreviewUIImage = basePreview
                }
            }
        }
    }

    private func generatePresetThumbnails() {
        guard let proxyCIImage else { return }
        let items = presets
        let engine = self.engine
        thumbnailTask?.cancel()
        thumbnailTask = Task.detached(priority: .utility) {
            for preset in items {
                if Task.isCancelled { return }
                if let thumb = engine.renderPresetThumbnail(from: proxyCIImage, parameters: preset.parameters, size: 120) {
                    await MainActor.run {
                        self.presetThumbnails[preset.id] = thumb
                    }
                }
            }
        }
    }

    private func generateThumbnail(for preset: PhotoPreset) {
        guard let proxyCIImage else { return }
        let engine = self.engine
        Task.detached(priority: .utility) {
            if let thumb = engine.renderPresetThumbnail(from: proxyCIImage, parameters: preset.parameters, size: 120) {
                await MainActor.run {
                    self.presetThumbnails[preset.id] = thumb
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

import SwiftUI

struct EnhancePanelView: View {
    @Bindable var viewModel: EditorViewModel

    @State private var tokenInput = ""
    @State private var isEditingToken = false
    @State private var showDeleteModelAlert = false

    var body: some View {
        VStack(spacing: 12) {
            modeSelector

            if viewModel.isRunningAIUpscale {
                runningCard
            } else {
                if viewModel.isAIUpscaleApplied, !viewModel.aiResultSummary.isEmpty {
                    resultBanner
                }

                switch viewModel.selectedEnhanceMode {
                case .faceRestore:
                    faceRestorePanel
                case .upscale:
                    upscalePanel
                case .cloudPro:
                    cloudPanel
                }
            }
        }
        .alert("Xóa mô hình GFPGAN?", isPresented: $showDeleteModelAlert) {
            Button("Xóa mô hình", role: .destructive) {
                viewModel.deleteGFPGANModel()
            }
            Button("Hủy", role: .cancel) {}
        } message: {
            Text("Mô hình chiếm khoảng \(viewModel.gfpganDiskSizeMB) MB. Bạn có thể tải lại bất cứ lúc nào.")
        }
        .onAppear {
            viewModel.refreshGFPGANStatus()
            viewModel.refreshGeminiAPIKeyStatus()
            if viewModel.hasGeminiAPIKey && viewModel.availableGeminiModels.isEmpty && !viewModel.isLoadingGeminiModels {
                viewModel.loadGeminiModels()
            }
        }
    }

    // MARK: - Shared sections

    private var modeSelector: some View {
        LiquidGlassGroup(spacing: 8) {
            HStack(spacing: 8) {
                ForEach(AIEnhanceMode.allCases) { mode in
                    let isSelected = viewModel.selectedEnhanceMode == mode
                    Button {
                        viewModel.selectedEnhanceMode = mode
                    } label: {
                        VStack(spacing: 4) {
                            Image(systemName: mode.symbolName)
                                .font(.system(size: 16, weight: .semibold))
                            Text(mode.title)
                                .font(.caption2.weight(isSelected ? .semibold : .medium))
                                .lineLimit(1)
                                .minimumScaleFactor(0.8)
                        }
                        .foregroundStyle(isSelected ? Color.white : Color.primary)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 9)
                    }
                    .liquidGlassSurface(
                        cornerRadius: 12,
                        tint: isSelected ? Color.accentColor : nil,
                        interactive: true
                    )
                    .disabled(viewModel.isRunningAIUpscale)
                }
            }
        }
    }

    private var resultBanner: some View {
        HStack(spacing: 8) {
            Image(systemName: "checkmark.seal.fill")
                .foregroundStyle(.green)
            VStack(alignment: .leading, spacing: 2) {
                Text(viewModel.aiResultSummary)
                    .font(.caption.weight(.medium))
                    .foregroundStyle(.primary)
                    .fixedSize(horizontal: false, vertical: true)
                Text("Nhấn giữ ảnh phía trên để so sánh trước/sau.")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 8)
            Button("Hoàn nguyên") {
                viewModel.revertAIUpscale()
            }
            .font(.caption.weight(.semibold))
        }
        .padding(12)
        .background(AppTheme.cardSurface(cornerRadius: 16))
    }

    private var runningCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(viewModel.aiUpscaleStatusText.isEmpty ? "Đang xử lý AI..." : viewModel.aiUpscaleStatusText)
                    .font(.caption.weight(.medium))
                    .foregroundStyle(.primary)
                Spacer()
                Text("\(Int((viewModel.aiUpscaleProgress * 100).rounded()))%")
                    .font(.caption.monospacedDigit().weight(.semibold))
                    .foregroundStyle(Color.accentColor)
            }

            ProgressView(value: viewModel.aiUpscaleProgress)
                .tint(Color.accentColor)

            Button(role: .destructive) {
                viewModel.cancelAIUpscale()
            } label: {
                Label("Hủy xử lý", systemImage: "xmark.circle")
                    .font(.subheadline.weight(.semibold))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 6)
            }
            .liquidGlassButton(prominent: false, tint: .red)
        }
        .padding(12)
        .background(AppTheme.cardSurface(cornerRadius: 16))
    }

    // MARK: - Face restoration (GFPGAN)

    private var faceRestorePanel: some View {
        VStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 12) {
                VStack(alignment: .leading, spacing: 3) {
                    Label("Phục hồi khuôn mặt", systemImage: "face.smiling")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.primary)

                    Text("GFPGAN v1.4 · Dò khuôn mặt bằng Apple Vision · Ngoại tuyến sau khi tải mô hình")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Text("Tái tạo mắt, lông mi, môi, tóc và vân da cho khuôn mặt bị nhòe hoặc mất nét. Vùng tay, áo và hậu cảnh chỉ cải thiện ở mức vừa phải.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(12)
            .background(AppTheme.cardSurface(cornerRadius: 16))

            if viewModel.isDownloadingGFPGAN {
                downloadProgressCard
            } else if !viewModel.isGFPGANInstalled {
                downloadPromptCard
            } else {
                faceControlsCard
            }
        }
    }

    private var downloadPromptCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label("Cần tải mô hình AI (khoảng 322 MB)", systemImage: "arrow.down.circle")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.primary)

            Text("Mô hình được tải một lần và lưu trên iPhone, không làm tăng dung lượng gói ứng dụng. Nên kết nối Wi-Fi. Bạn có thể xóa mô hình bất cứ lúc nào.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            Button {
                viewModel.downloadGFPGANModel()
            } label: {
                Label("Tải mô hình GFPGAN", systemImage: "icloud.and.arrow.down")
                    .font(.subheadline.weight(.semibold))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 8)
            }
            .liquidGlassButton(prominent: true, tint: Color.accentColor)
        }
        .padding(12)
        .background(AppTheme.cardSurface(cornerRadius: 16))
    }

    private var downloadProgressCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(viewModel.gfpganDownloadStatus.isEmpty ? "Đang tải mô hình..." : viewModel.gfpganDownloadStatus)
                    .font(.caption.weight(.medium))
                    .foregroundStyle(.primary)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer()
                Text("\(Int((viewModel.gfpganDownloadProgress * 100).rounded()))%")
                    .font(.caption.monospacedDigit().weight(.semibold))
                    .foregroundStyle(Color.accentColor)
            }

            ProgressView(value: viewModel.gfpganDownloadProgress)
                .tint(Color.accentColor)

            Button(role: .destructive) {
                viewModel.cancelGFPGANDownload()
            } label: {
                Label("Hủy tải", systemImage: "xmark.circle")
                    .font(.subheadline.weight(.semibold))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 6)
            }
            .liquidGlassButton(prominent: false, tint: .red)
        }
        .padding(12)
        .background(AppTheme.cardSurface(cornerRadius: 16))
    }

    private var faceControlsCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Label("Cường độ phục hồi", systemImage: "slider.horizontal.3")
                        .font(.caption.weight(.medium))
                        .foregroundStyle(.secondary)
                    Spacer()
                    Text("\(Int((viewModel.faceRestoreStrength * 100).rounded()))%")
                        .font(.caption.monospacedDigit().weight(.semibold))
                        .foregroundStyle(Color.accentColor)
                }
                Slider(value: $viewModel.faceRestoreStrength, in: 0.5...1.0)
                    .tint(Color.accentColor)
            }

            Toggle(isOn: $viewModel.combineFaceWithUpscale) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Kết hợp tăng độ phân giải Real-ESRGAN (2x)")
                        .font(.caption.weight(.medium))
                        .foregroundStyle(.primary)
                    Text("Làm nét cả nền và quần áo, xử lý lâu hơn.")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            }
            .tint(Color.accentColor)

            Button {
                viewModel.runFaceRestoration()
            } label: {
                Label("Phục hồi khuôn mặt (AI)", systemImage: "wand.and.sparkles")
                    .font(.subheadline.weight(.semibold))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 8)
            }
            .liquidGlassButton(prominent: true, tint: Color.accentColor)

            HStack {
                Label("Mô hình đã cài: \(viewModel.gfpganDiskSizeMB) MB", systemImage: "internaldrive")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                Spacer()
                Button("Xóa mô hình", role: .destructive) {
                    showDeleteModelAlert = true
                }
                .font(.caption2.weight(.semibold))
            }
        }
        .padding(12)
        .background(AppTheme.cardSurface(cornerRadius: 16))
    }

    // MARK: - Real-ESRGAN upscale

    private var upscalePanel: some View {
        VStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 12) {
                VStack(alignment: .leading, spacing: 3) {
                    Label("AI Tái tạo điểm ảnh", systemImage: "sparkles.rectangle.stack")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.primary)

                    Text("Real-ESRGAN x4plus · Xử lý ngoại tuyến trên iPhone")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }

                LiquidGlassGroup(spacing: 8) {
                    HStack(spacing: 8) {
                        ForEach(AIUpscaleFactor.allCases) { factor in
                            let isSelected = viewModel.selectedUpscaleFactor == factor
                            Button {
                                viewModel.selectedUpscaleFactor = factor
                            } label: {
                                Text(factor.title)
                                    .font(.caption.weight(isSelected ? .semibold : .medium))
                                    .foregroundStyle(isSelected ? Color.white : Color.primary)
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 10)
                            }
                            .liquidGlassSurface(
                                cornerRadius: 12,
                                tint: isSelected ? Color.accentColor : nil,
                                interactive: true
                            )
                        }
                    }
                }

                HStack {
                    Label("Kích thước dự kiến", systemImage: "arrow.up.left.and.arrow.down.right")
                        .font(.caption.weight(.medium))
                        .foregroundStyle(.secondary)
                    Spacer()
                    Text(expectedResolutionText)
                        .font(.caption.monospacedDigit().weight(.semibold))
                        .foregroundStyle(Color.accentColor)
                }
            }
            .padding(12)
            .background(AppTheme.cardSurface(cornerRadius: 16))

            if !viewModel.isAIModelAvailable {
                Label(
                    "Không tìm thấy mô hình AI Real-ESRGAN trong bản dựng này.",
                    systemImage: "exclamationmark.triangle"
                )
                .font(.caption)
                .foregroundStyle(.red)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(12)
                .background(AppTheme.cardSurface(cornerRadius: 16))
            } else {
                VStack(spacing: 10) {
                    Button {
                        viewModel.runAIUpscale()
                    } label: {
                        Label(
                            viewModel.isAIUpscaleApplied
                                ? "Chạy lại AI (\(viewModel.selectedUpscaleFactor.shortTitle))"
                                : "Tăng chất lượng bằng AI (\(viewModel.selectedUpscaleFactor.shortTitle))",
                            systemImage: "wand.and.sparkles"
                        )
                        .font(.subheadline.weight(.semibold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 8)
                    }
                    .liquidGlassButton(prominent: true, tint: Color.accentColor)

                    Text("Mô hình AI sẽ tự chia nhỏ ảnh thành từng vùng để tái tạo chi tiết và khử mờ/vỡ hạt, giữ nguyên độ nét ở giới hạn tối đa 4096 px.")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(12)
                .background(AppTheme.cardSurface(cornerRadius: 16))
            }
        }
    }

    private var expectedResolutionText: String {
        guard let originalSize = viewModel.originalImageSize, originalSize.width > 0, originalSize.height > 0 else {
            return "Theo tỷ lệ \(viewModel.selectedUpscaleFactor.shortTitle)"
        }
        let ow = Int(originalSize.width.rounded())
        let oh = Int(originalSize.height.rounded())
        let target = NeuralUpscalerEngine.targetOutputSize(for: originalSize, factor: viewModel.selectedUpscaleFactor)
        let tw = Int(target.width.rounded())
        let th = Int(target.height.rounded())
        return "\(ow)x\(oh) -> \(tw)x\(th) px"
    }

    // MARK: - Cloud AI (Google Gemini)

    private var cloudPanel: some View {
        VStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 12) {
                VStack(alignment: .leading, spacing: 3) {
                    Label("AI Đám mây (Google Gemini)", systemImage: "cloud.bolt")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.primary)

                    Text("Khử mờ và tái tạo toàn ảnh · Dùng khóa API từ Google AI Studio")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }

                tokenSection
            }
            .padding(12)
            .background(AppTheme.cardSurface(cornerRadius: 16))

            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Label("Mô hình của tài khoản", systemImage: "cpu")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.primary)
                    Spacer()
                    if viewModel.hasGeminiAPIKey {
                        Button {
                            viewModel.loadGeminiModels(force: true)
                        } label: {
                            if viewModel.isLoadingGeminiModels {
                                ProgressView()
                                    .controlSize(.small)
                            } else {
                                Label("Tải lại", systemImage: "arrow.clockwise")
                                    .font(.caption.weight(.semibold))
                            }
                        }
                        .disabled(viewModel.isLoadingGeminiModels)
                    }
                }

                if !viewModel.hasGeminiAPIKey {
                    Text("Lưu khóa API ở trên để tải danh sách mô hình mới nhất của tài khoản.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                } else if viewModel.isLoadingGeminiModels && viewModel.availableGeminiModels.isEmpty {
                    HStack(spacing: 8) {
                        ProgressView()
                            .controlSize(.small)
                        Text("Đang tải danh sách mô hình từ Google...")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                } else if let error = viewModel.geminiModelsError, viewModel.availableGeminiModels.isEmpty {
                    VStack(alignment: .leading, spacing: 8) {
                        Label(error, systemImage: "exclamationmark.triangle")
                            .font(.caption)
                            .foregroundStyle(.red)
                            .fixedSize(horizontal: false, vertical: true)
                        Button {
                            viewModel.loadGeminiModels(force: true)
                        } label: {
                            Label("Thử tải lại", systemImage: "arrow.clockwise")
                                .font(.caption.weight(.semibold))
                        }
                    }
                } else {
                    Text(
                        viewModel.showAllGeminiModels
                            ? "Hiển thị tất cả \(viewModel.displayedGeminiModels.count) mô hình hỗ trợ tạo nội dung."
                            : "Tìm thấy \(viewModel.displayedGeminiModels.count) mô hình ảnh mới nhất trên tài khoản."
                    )
                    .font(.caption2)
                    .foregroundStyle(.secondary)

                    if let error = viewModel.geminiModelsError {
                        Text(error)
                            .font(.caption2)
                            .foregroundStyle(.red)
                            .fixedSize(horizontal: false, vertical: true)
                    }

                    VStack(spacing: 8) {
                        ForEach(viewModel.displayedGeminiModels) { model in
                            let isSelected = viewModel.selectedGeminiModel?.id == model.id
                            Button {
                                viewModel.selectGeminiModel(model)
                            } label: {
                                HStack(spacing: 10) {
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(model.shortTitle)
                                            .font(.caption.weight(.semibold))
                                        Text(model.id)
                                            .font(.caption2.monospaced())
                                            .opacity(0.85)
                                        if !model.description.isEmpty {
                                            Text(model.description)
                                                .font(.caption2)
                                                .lineLimit(1)
                                                .opacity(0.75)
                                        }
                                    }
                                    Spacer(minLength: 4)
                                    Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                                        .font(.system(size: 16, weight: .semibold))
                                }
                                .foregroundStyle(isSelected ? Color.white : Color.primary)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(.horizontal, 12)
                                .padding(.vertical, 10)
                            }
                            .liquidGlassSurface(
                                cornerRadius: 12,
                                tint: isSelected ? Color.accentColor : nil,
                                interactive: true
                            )
                        }
                    }

                    if viewModel.hasNonImageModelsHidden {
                        Toggle("Hiện tất cả mô hình của tài khoản", isOn: $viewModel.showAllGeminiModels)
                            .font(.caption)
                            .tint(Color.accentColor)
                    }
                }

                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Label("Giữ nét gốc", systemImage: "slider.horizontal.3")
                            .font(.caption.weight(.medium))
                            .foregroundStyle(.secondary)
                        Spacer()
                        Text("\(Int((viewModel.cloudFidelity * 100).rounded()))%")
                            .font(.caption.monospacedDigit().weight(.semibold))
                            .foregroundStyle(Color.accentColor)
                    }
                    Slider(value: $viewModel.cloudFidelity, in: 0.0...1.0)
                        .tint(Color.accentColor)
                    Text("Thấp: AI vẽ lại nhiều chi tiết hơn. Cao: giữ sát khuôn mặt và ảnh gốc.")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }

                if viewModel.selectedGeminiModel?.supportsImageSize == true {
                    HStack {
                        Label("Độ phân giải", systemImage: "arrow.up.left.and.arrow.down.right")
                            .font(.caption.weight(.medium))
                            .foregroundStyle(.secondary)
                        Spacer()
                        Picker("Độ phân giải", selection: $viewModel.geminiImageSize) {
                            ForEach(GeminiImageSize.allCases) { size in
                                Text(size.title).tag(size)
                            }
                        }
                        .pickerStyle(.segmented)
                        .frame(width: 150)
                    }
                } else if let current = viewModel.selectedGeminiModel {
                    Text("\(current.shortTitle) dùng độ phân giải đầu ra mặc định.")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }

                Button {
                    viewModel.runCloudAIRestore()
                } label: {
                    Label("Chạy Google Gemini AI", systemImage: "cloud.bolt.fill")
                        .font(.subheadline.weight(.semibold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 8)
                }
                .liquidGlassButton(prominent: true, tint: Color.accentColor)
                .disabled(!viewModel.hasGeminiAPIKey || viewModel.selectedGeminiModel == nil)

                Text("Ảnh được thu nhỏ tối đa 1600 px rồi gửi tới máy chủ Google Gemini để xử lý (tính theo hạn mức hoặc credit Google Cloud gắn với khóa API). Khóa API được lưu an toàn trong Keychain của iPhone.")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(12)
            .background(AppTheme.cardSurface(cornerRadius: 16))
        }
    }

    @ViewBuilder
    private var tokenSection: some View {
        if viewModel.hasGeminiAPIKey && !isEditingToken {
            HStack(spacing: 8) {
                Image(systemName: "checkmark.seal.fill")
                    .foregroundStyle(.green)
                Text("Đã kết nối: \(viewModel.maskedGeminiAPIKey)")
                    .font(.caption.monospaced())
                    .foregroundStyle(.primary)
                Spacer(minLength: 4)
                Button("Đổi khóa") {
                    tokenInput = ""
                    isEditingToken = true
                }
                .font(.caption.weight(.semibold))
                Button("Xóa", role: .destructive) {
                    viewModel.clearGeminiAPIKey()
                }
                .font(.caption.weight(.semibold))
            }
        } else {
            VStack(alignment: .leading, spacing: 8) {
                SecureField("Dán khóa API Google Gemini (AIza...)", text: $tokenInput)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .font(.footnote.monospaced())
                    .padding(.horizontal, 10)
                    .padding(.vertical, 8)
                    .background(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .fill(AppTheme.dialFill)
                    )

                HStack(spacing: 8) {
                    Button {
                        viewModel.saveGeminiAPIKey(tokenInput)
                        if viewModel.hasGeminiAPIKey {
                            tokenInput = ""
                            isEditingToken = false
                        }
                    } label: {
                        Label("Lưu khóa", systemImage: "key.fill")
                            .font(.caption.weight(.semibold))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 6)
                    }
                    .liquidGlassButton(prominent: true, tint: Color.accentColor)
                    .disabled(!KeychainTokenStore.isPlausibleToken(tokenInput))

                    if viewModel.hasGeminiAPIKey {
                        Button("Hủy") {
                            tokenInput = ""
                            isEditingToken = false
                        }
                        .font(.caption.weight(.semibold))
                    }
                }

                Text("Lấy khóa tại aistudio.google.com/apikey")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
        }
    }
}

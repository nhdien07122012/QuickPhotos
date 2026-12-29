import PhotosUI
import SwiftUI

struct EditorView: View {
    @State private var viewModel = EditorViewModel()
    @State private var libraryBrowser = PhotoLibraryBrowser()
    @State private var loadingAssetID: String?
    @State private var selectedItem: PhotosPickerItem?
    @State private var showVersionSheet = false
    @State private var showExportOptions = false
    @State private var showSavePresetSheet = false
    @State private var showBatchApplySheet = false
    @State private var showReferenceStyleSheet = false
    @State private var showPresetBackupSheet = false
    @State private var newPresetName = ""

    var body: some View {
        TabView(selection: Binding(
            get: { viewModel.selectedTab },
            set: { viewModel.selectTab($0) }
        )) {
            ForEach(EditorTab.allCases) { tab in
                Tab(tab.title, systemImage: tab.symbolName, value: tab) {
                    NavigationStack {
                        Group {
                            if viewModel.hasImage {
                                editorContent(for: tab)
                            } else {
                                PhotoLibraryGridView(
                                    browser: libraryBrowser,
                                    activeTab: tab,
                                    pickerSelection: $selectedItem,
                                    loadingAssetID: loadingAssetID,
                                    onSelectAsset: { assetID in
                                        selectLibraryAsset(assetID)
                                    },
                                    onOpenReferenceAnalyzer: {
                                        showReferenceStyleSheet = true
                                    },
                                    onOpenBackupSync: {
                                        showPresetBackupSheet = true
                                    }
                                )
                            }
                        }
                        .background(AppTheme.screenBackground.ignoresSafeArea())
                        .navigationTitle(viewModel.hasImage ? tab.headerTitle : "QuickPhotos")
                        .navigationBarTitleDisplayMode(.inline)
                        .toolbar {
                            editorToolbarContent
                        }
                    }
                }
            }
        }
        .overlay(alignment: .top) {
            if let banner = viewModel.statusBanner {
                bannerView(banner)
                    .padding(.top, 58)
                    .padding(.horizontal, 16)
                    .transition(.move(edge: .top).combined(with: .opacity))
            }
        }
        .animation(.easeOut(duration: 0.2), value: viewModel.statusBanner)
        .onChange(of: selectedItem) { _, newItem in
            guard let newItem else { return }
            Task {
                if let data = try? await newItem.loadTransferable(type: Data.self) {
                    viewModel.loadImage(from: data)
                }
                selectedItem = nil
            }
        }
        .onChange(of: viewModel.selectedAdvancedSubTab) { _, newSubTab in
            if viewModel.hasImage && viewModel.selectedTab == .advanced && newSubTab == .beauty {
                viewModel.prepareSkinMasksIfNeeded()
            }
        }
        .onChange(of: viewModel.selectedTab) { _, newTab in
            if viewModel.hasImage && newTab == .advanced && viewModel.selectedAdvancedSubTab == .beauty {
                viewModel.prepareSkinMasksIfNeeded()
            }
        }
        .sheet(isPresented: $showVersionSheet) {
            versionInfoSheet
        }
        .sheet(isPresented: $showSavePresetSheet) {
            savePresetSheet
        }
        .sheet(isPresented: $showBatchApplySheet) {
            BatchApplyView(
                sourceParameters: viewModel.parameters,
                activePresetName: viewModel.activePresetName,
                defaultFormat: viewModel.exportFormat,
                exportQuality: viewModel.exportQuality
            ) { result in
                viewModel.handleBatchCompleted(result)
            }
        }
        .sheet(isPresented: $showReferenceStyleSheet) {
            ReferenceStyleSheetView(
                currentPreviewProxy: viewModel.currentProxyForStylePreview,
                hasActiveImage: viewModel.hasImage
            ) { name, extractedParams, applyImmediately in
                viewModel.saveAnalyzedPreset(
                    name: name,
                    parameters: extractedParams,
                    applyImmediately: applyImmediately
                )
            }
        }
        .sheet(isPresented: $showPresetBackupSheet) {
            PresetBackupSheetView(viewModel: viewModel)
        }
        .confirmationDialog("Tùy chọn xuất ảnh", isPresented: $showExportOptions, titleVisibility: .visible) {
            if viewModel.parameters.background.mode == .transparent {
                Button("PNG (Giữ nền trong suốt — khuyên dùng)") {
                    viewModel.exportFormat = .png
                    viewModel.saveEditedPhoto()
                }
                Button(ExportFormat.heic.title) {
                    viewModel.exportFormat = .heic
                    viewModel.saveEditedPhoto()
                }
                Button(ExportFormat.jpeg.title) {
                    viewModel.exportFormat = .jpeg
                    viewModel.saveEditedPhoto()
                }
            } else {
                ForEach(ExportFormat.allCases) { format in
                    Button(format.title) {
                        viewModel.exportFormat = format
                        viewModel.saveEditedPhoto()
                    }
                }
            }
            Button("Hủy", role: .cancel) {}
        }
    }

    @ToolbarContentBuilder
    private var editorToolbarContent: some ToolbarContent {
        if viewModel.hasImage {
            ToolbarItemGroup(placement: .topBarLeading) {
                Button {
                    viewModel.closeCurrentImage()
                } label: {
                    Image(systemName: "photo.on.rectangle")
                }
                .accessibilityLabel("Thư viện ảnh")

                Button {
                    viewModel.undo()
                } label: {
                    Image(systemName: "arrow.uturn.backward")
                }
                .disabled(!viewModel.canUndo)
                .accessibilityLabel("Hoàn tác")

                Button {
                    viewModel.redo()
                } label: {
                    Image(systemName: "arrow.uturn.forward")
                }
                .disabled(!viewModel.canRedo)
                .accessibilityLabel("Làm lại")
            }

            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    Button {
                        viewModel.toggleHistogram()
                    } label: {
                        Label(
                            viewModel.showHistogram ? "Ẩn biểu đồ RGB" : "Hiện biểu đồ RGB",
                            systemImage: "chart.bar.xaxis"
                        )
                    }

                    Button {
                        viewModel.applyAutoEnhance()
                    } label: {
                        Label("Tự động cân bằng", systemImage: "wand.and.stars")
                    }

                    Button {
                        newPresetName = ""
                        showSavePresetSheet = true
                    } label: {
                        Label("Lưu thành preset", systemImage: "bookmark.fill")
                    }

                    Divider()

                    Button {
                        viewModel.copyCurrentEdits()
                    } label: {
                        Label("Sao chép bộ lọc", systemImage: "doc.on.doc")
                    }
                    .disabled(viewModel.parameters.isIdentity)

                    Button {
                        viewModel.pasteCopiedEdits()
                    } label: {
                        Label("Dán bộ lọc", systemImage: "doc.on.clipboard")
                    }
                    .disabled(!viewModel.hasCopiedParameters)

                    Button {
                        showBatchApplySheet = true
                    } label: {
                        Label("Áp dụng cho nhiều ảnh", systemImage: "photo.stack")
                    }
                    .disabled(viewModel.parameters.isIdentity)

                    Button {
                        showReferenceStyleSheet = true
                    } label: {
                        Label("Tạo bộ lọc từ ảnh mẫu", systemImage: "wand.and.rays")
                    }

                    Button {
                        showPresetBackupSheet = true
                    } label: {
                        Label("Sao lưu & Đồng bộ Drive", systemImage: "icloud.and.arrow.up")
                    }

                    Divider()

                    Button(role: .destructive) {
                        viewModel.resetAll()
                    } label: {
                        Label("Đặt lại tất cả", systemImage: "arrow.counterclockwise")
                    }
                    .disabled(viewModel.parameters.isIdentity)

                    Divider()

                    Button {
                        showVersionSheet = true
                    } label: {
                        Label("Phiên bản \(AppVersion.uiVersion)", systemImage: "info.circle")
                    }
                } label: {
                    Image(systemName: "ellipsis")
                }
                .accessibilityLabel("Tùy chọn khác")
            }

            ToolbarItem(placement: .confirmationAction) {
                Button {
                    showExportOptions = true
                } label: {
                    if viewModel.isExporting {
                        ProgressView()
                    } else {
                        Text("Lưu")
                    }
                }
                .disabled(viewModel.isExporting)
            }
        } else {
            ToolbarItemGroup(placement: .topBarLeading) {
                Button {
                    showPresetBackupSheet = true
                } label: {
                    Image(systemName: "icloud.and.arrow.up")
                }
                .accessibilityLabel("Sao lưu & Đồng bộ Drive")

                Button {
                    showReferenceStyleSheet = true
                } label: {
                    Image(systemName: "wand.and.rays")
                }
                .accessibilityLabel("Tạo bộ lọc từ ảnh mẫu")
            }

            ToolbarItem(placement: .topBarTrailing) {
                Button(AppVersion.uiVersion) {
                    showVersionSheet = true
                }
            }
        }
    }

    private func editorContent(for tab: EditorTab) -> some View {
        GeometryReader { geometry in
            let isAdjustTab = (tab == .adjust)
            let canvasRatio: CGFloat = isAdjustTab ? 0.65 : 0.52

            VStack(spacing: 8) {
                ZStack(alignment: .topTrailing) {
                    ZoomableImageCanvas(
                        image: viewModel.displayedUIImage,
                        liveCIImage: viewModel.displayedCIImage,
                        isLoading: viewModel.isLoadingPhoto,
                        showTransparencyGrid: viewModel.parameters.background.mode == .transparent && !viewModel.isComparingOriginal,
                        isComparingOriginal: $viewModel.isComparingOriginal
                    )
                    .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                    .overlay {
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .strokeBorder(AppTheme.cardBorder, lineWidth: 0.8)
                    }

                    if viewModel.showHistogram, let histogram = viewModel.histogramData {
                        HistogramOverlayView(data: histogram)
                            .padding(10)
                    }
                }
                .overlay(alignment: .bottom) {
                    if viewModel.isRunningAIUpscale {
                        aiProgressCanvasBadge
                            .padding(.bottom, 10)
                            .padding(.horizontal, 12)
                    } else if let hud = viewModel.activeHUDLabel, !viewModel.isComparingOriginal {
                        hudCapsule(text: hud)
                            .padding(.bottom, 10)
                    } else if isAdjustTab && !viewModel.isComparingOriginal {
                        activeControlBadge
                            .padding(.bottom, 10)
                    }
                }
                .padding(.horizontal, 12)
                .frame(height: max(220, geometry.size.height * canvasRatio))

                if isAdjustTab {
                    BasicAdjustmentDialView(
                        selectedControl: $viewModel.selectedBasicControl,
                        parameters: viewModel.parameters,
                        isAIUpscaleApplied: viewModel.isAIUpscaleApplied,
                        isRunningAIUpscale: viewModel.isRunningAIUpscale,
                        onAutoEnhance: {
                            viewModel.applyAutoEnhance()
                        },
                        onQuickAIUpscale: {
                            if viewModel.isAIUpscaleApplied {
                                viewModel.selectedAdvancedSubTab = .enhance
                                viewModel.selectedEnhanceMode = .upscale
                                viewModel.selectTab(.advanced)
                            } else {
                                viewModel.runAIUpscale(factor: .x2)
                            }
                        },
                        onEditingChanged: { editing in
                            if editing {
                                viewModel.beginSliderEditing()
                            } else {
                                viewModel.endSliderEditing()
                            }
                        },
                        onValueChanged: { control, newValue in
                            viewModel.updateParameter(newValue, for: control)
                        },
                        onResetControl: { control in
                            viewModel.resetSingle(control)
                        }
                    )
                    .padding(.top, 2)
                } else {
                    ScrollView {
                        tabContentView(for: tab)
                            .padding(.horizontal, 12)
                            .padding(.top, 4)
                            .padding(.bottom, 24)
                    }
                }
            }
            .padding(.top, 4)
        }
    }

    private var aiProgressCanvasBadge: some View {
        HStack(spacing: 10) {
            ProgressView(value: viewModel.aiUpscaleProgress)
                .frame(width: 90)
                .tint(Color.accentColor)

            Text(viewModel.aiUpscaleStatusText.isEmpty ? "Đang chạy AI..." : viewModel.aiUpscaleStatusText)
                .font(.caption2.weight(.medium))
                .foregroundStyle(.primary)
                .lineLimit(1)

            Button("Hủy") {
                viewModel.cancelAIUpscale()
            }
            .font(.caption2.weight(.semibold))
            .foregroundStyle(.red)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 7)
        .liquidGlassCapsule()
    }

    private var activeControlBadge: some View {
        let control = viewModel.selectedBasicControl
        let val = viewModel.parameters.value(for: control)
        let scaled = Int((val * 100).rounded())
        let labelText: String = scaled == 0
            ? control.title.uppercased()
            : "\(control.title.uppercased()) \(scaled > 0 ? "+\(scaled)" : "\(scaled)")"

        return hudCapsule(text: labelText)
    }

    private func hudCapsule(text: String) -> some View {
        Text(text)
            .font(.caption.weight(.semibold).monospacedDigit())
            .foregroundStyle(.primary)
            .padding(.horizontal, 12)
            .padding(.vertical, 5)
            .liquidGlassCapsule()
    }

    @ViewBuilder
    private func tabContentView(for tab: EditorTab) -> some View {
        switch tab {
        case .adjust:
            EmptyView()

        case .filters:
            PresetStripView(
                builtInPresets: viewModel.builtInPresets,
                userPresets: viewModel.userPresets,
                thumbnails: viewModel.presetThumbnails,
                activePresetID: viewModel.activePresetID,
                intensity: $viewModel.presetIntensity,
                onSelectPreset: { preset in
                    viewModel.applyPreset(preset)
                },
                onIntensityEditingChanged: { editing in
                    if editing {
                        viewModel.beginPresetIntensityEditing()
                    } else {
                        viewModel.endPresetIntensityEditing()
                    }
                },
                onIntensityChanged: { intensity in
                    viewModel.updatePresetIntensity(intensity)
                },
                onRequestSavePreset: {
                    newPresetName = ""
                    showSavePresetSheet = true
                },
                onDeletePreset: { preset in
                    viewModel.deletePreset(preset)
                },
                canCopyCurrentEdits: !viewModel.parameters.isIdentity,
                hasCopiedParameters: viewModel.hasCopiedParameters,
                onCopyEdits: {
                    viewModel.copyCurrentEdits()
                },
                onPasteEdits: {
                    viewModel.pasteCopiedEdits()
                },
                onOpenBatchApply: {
                    showBatchApplySheet = true
                },
                onOpenReferenceAnalyzer: {
                    showReferenceStyleSheet = true
                },
                onOpenBackupSync: {
                    showPresetBackupSheet = true
                }
            )

        case .advanced:
            VStack(spacing: 12) {
                ScrollView(.horizontal, showsIndicators: false) {
                    LiquidGlassGroup(spacing: 8) {
                        HStack(spacing: 8) {
                            ForEach(AdvancedSubTab.allCases) { sub in
                                let isSelected = viewModel.selectedAdvancedSubTab == sub
                                Button {
                                    viewModel.selectedAdvancedSubTab = sub
                                } label: {
                                    HStack(spacing: 5) {
                                        Image(systemName: sub.symbolName)
                                            .font(.caption.weight(.semibold))
                                        Text(sub.title)
                                            .font(.caption.weight(isSelected ? .semibold : .medium))
                                            .lineLimit(1)
                                    }
                                    .foregroundStyle(isSelected ? Color.white : Color.primary)
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 8)
                                }
                                .liquidGlassSurface(
                                    cornerRadius: 12,
                                    tint: isSelected ? Color.accentColor : nil,
                                    interactive: true
                                )
                            }
                        }
                    }
                    .padding(.vertical, 1)
                }

                switch viewModel.selectedAdvancedSubTab {
                case .tone:
                    ToneCurvePreviewView(parameters: viewModel.parameters)
                    sliderList(for: AdjustmentControl.advancedToneControls)

                case .color:
                    ColorMixerPanelView(
                        selectedChannel: $viewModel.selectedHSLChannel,
                        hslMix: viewModel.parameters.hslMix,
                        colorGrading: viewModel.parameters.colorGrading,
                        onEditingChanged: { editing in
                            if editing {
                                viewModel.beginSliderEditing()
                            } else {
                                viewModel.endSliderEditing()
                            }
                        },
                        onUpdateHSL: { channel, h, s, l in
                            viewModel.updateHSL(channel: channel, hue: h, saturation: s, luminance: l)
                        },
                        onResetHSLChannel: { channel in
                            viewModel.resetHSLChannel(channel)
                        },
                        onUpdateColorGrading: { updater in
                            viewModel.updateColorGrading(updater)
                        },
                        onResetColorGrading: {
                            viewModel.resetColorGrading()
                        }
                    )

                case .effects:
                    sliderList(for: AdjustmentControl.advancedEffectControls)

                case .beauty:
                    SkinRetouchPanelView(
                        skin: viewModel.parameters.skin,
                        isPreparingMasks: viewModel.isPreparingSkinMasks,
                        detectedFaceCount: viewModel.detectedFaceCountForBeauty,
                        onEditingChanged: { editing in
                            if editing {
                                viewModel.beginSliderEditing()
                            } else {
                                viewModel.endSliderEditing()
                            }
                        },
                        onUpdate: { updater, title, val in
                            viewModel.updateSkinRetouch(updater, hudTitle: title, hudValue: val)
                        },
                        onToggleProtectEyesAndLips: { enabled in
                            viewModel.toggleSkinProtectEyesAndLips(enabled)
                        },
                        onReset: {
                            viewModel.resetSkinRetouch()
                        }
                    )

                case .enhance:
                    EnhancePanelView(viewModel: viewModel)
                }
            }

        case .background:
            BackgroundPanelView(
                background: viewModel.parameters.background,
                isGeneratingMask: viewModel.isGeneratingMask,
                errorMessage: viewModel.maskErrorMessage,
                onSelectMode: { mode in
                    viewModel.setBackgroundMode(mode)
                },
                onEditingChanged: { editing in
                    if editing {
                        viewModel.beginSliderEditing()
                    } else {
                        viewModel.endSliderEditing()
                    }
                },
                onUpdate: { updater in
                    viewModel.updateBackground(updater)
                },
                onReset: {
                    viewModel.resetBackground()
                }
            )

        case .crop:
            CropControlsView(
                crop: viewModel.parameters.crop,
                onEditingChanged: { editing in
                    if editing {
                        viewModel.beginSliderEditing()
                    } else {
                        viewModel.endSliderEditing()
                    }
                },
                onSelectRatio: { ratio in
                    viewModel.setAspectRatio(ratio)
                },
                onStraighten: { degrees in
                    viewModel.updateStraighten(degrees)
                },
                onRotateLeft: {
                    viewModel.rotateLeft()
                },
                onRotateRight: {
                    viewModel.rotateRight()
                },
                onFlipHorizontal: {
                    viewModel.toggleFlipHorizontal()
                },
                onFlipVertical: {
                    viewModel.toggleFlipVertical()
                },
                onResetCrop: {
                    viewModel.resetCrop()
                }
            )
        }
    }

    private func sliderList(for controls: [AdjustmentControl]) -> some View {
        LazyVStack(spacing: 8) {
            ForEach(controls) { control in
                AdjustmentSliderRow(
                    control: control,
                    value: viewModel.parameters.value(for: control),
                    onEditingChanged: { editing in
                        if editing {
                            viewModel.beginSliderEditing()
                        } else {
                            viewModel.endSliderEditing()
                        }
                    },
                    onValueChanged: { newValue in
                        viewModel.updateParameter(newValue, for: control)
                    },
                    onReset: {
                        viewModel.resetSingle(control)
                    }
                )
            }
        }
    }

    private func selectLibraryAsset(_ assetID: String) {
        guard loadingAssetID == nil else { return }
        loadingAssetID = assetID
        Task {
            if let data = await libraryBrowser.loadFullImageData(for: assetID) {
                viewModel.loadImage(from: data)
            }
            loadingAssetID = nil
        }
    }

    private func emptyStateView(for tab: EditorTab) -> some View {
        VStack(spacing: 20) {
            Spacer()

            VStack(spacing: 16) {
                Image(systemName: tab.symbolName)
                    .font(.system(size: 38, weight: .medium))
                    .foregroundStyle(Color.accentColor)
                    .frame(width: 82, height: 82)
                    .liquidGlassCircle()

                VStack(spacing: 8) {
                    Text(emptyTitle(for: tab))
                        .font(.title3.weight(.semibold))
                        .foregroundStyle(.primary)
                        .multilineTextAlignment(.center)

                    Text(emptySubtitle(for: tab))
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                }

                HStack(spacing: 8) {
                    featurePill(symbol: "bolt.fill", text: "Metal 120Hz")
                    featurePill(symbol: "wand.and.rays", text: "Ảnh mẫu AI")
                    featurePill(symbol: "icloud.and.arrow.up", text: "Đồng bộ Drive")
                }

                PhotosPicker(selection: $selectedItem, matching: .images) {
                    Label("Chọn ảnh từ Thư viện", systemImage: "photo.on.rectangle.angled")
                        .font(.subheadline.weight(.semibold))
                        .padding(.horizontal, 14)
                        .padding(.vertical, 8)
                }
                .liquidGlassButton(prominent: true, tint: Color.accentColor)

                if tab == .filters {
                    HStack(spacing: 8) {
                        Button {
                            showReferenceStyleSheet = true
                        } label: {
                            Label("Từ ảnh mẫu", systemImage: "wand.and.rays")
                                .font(.caption.weight(.semibold))
                                .padding(.vertical, 6)
                        }
                        .liquidGlassButton(prominent: false, tint: Color.accentColor)

                        Button {
                            showPresetBackupSheet = true
                        } label: {
                            Label("Đồng bộ Drive", systemImage: "icloud.and.arrow.down")
                                .font(.caption.weight(.semibold))
                                .padding(.vertical, 6)
                        }
                        .liquidGlassButton(prominent: false, tint: Color.accentColor)
                    }
                }
            }
            .frame(maxWidth: .infinity)
            .padding(24)
            .background(AppTheme.cardSurface(cornerRadius: 24))
            .padding(.horizontal, 20)

            Spacer()

            Text(AppVersion.fullVersion)
                .font(.caption.monospacedDigit())
                .foregroundStyle(.secondary)
                .padding(.bottom, 12)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func featurePill(symbol: String, text: String) -> some View {
        Label(text, systemImage: symbol)
            .font(.caption2.weight(.semibold))
            .foregroundStyle(.secondary)
            .padding(.horizontal, 9)
            .padding(.vertical, 5)
            .background(
                Capsule()
                    .fill(AppTheme.dialFill)
            )
    }

    private func emptyTitle(for tab: EditorTab) -> String {
        switch tab {
        case .adjust:
            return "Điều chỉnh ảnh nhanh"
        case .filters:
            return "Bộ lọc & Preset tự lưu"
        case .advanced:
            return "Chỉnh màu & Hiệu ứng nâng cao"
        case .background:
            return "Tách nền & Xóa phông"
        case .crop:
            return "Cắt xén & Cân bằng ảnh"
        }
    }

    private func emptySubtitle(for tab: EditorTab) -> String {
        switch tab {
        case .adjust:
            return "Chọn một bức ảnh để tinh chỉnh 15 thông số ánh sáng, màu sắc và độ nét theo phong cách iPhone."
        case .filters:
            return "Áp dụng nhanh các bộ lọc màu có sẵn hoặc lưu lại công thức chỉnh ảnh riêng của bạn."
        case .advanced:
            return "Can thiệp sâu vào đường cong sắc độ, trộn màu HSL, hiệu ứng phim, làm đẹp da và tăng chất lượng Siêu nét."
        case .background:
            return "Tự động tách chủ thể để làm mờ hậu cảnh, xóa nền trong suốt xuất PNG hoặc thay phông màu mới."
        case .crop:
            return "Thay đổi tỷ lệ khung hình, xoay, lật và căn thẳng đường chân trời chính xác."
        }
    }

    private func bannerView(_ banner: StatusBanner) -> some View {
        HStack(spacing: 8) {
            Image(systemName: banner.style.symbolName)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(bannerColor(for: banner.style))

            Text(banner.message)
                .font(.caption.weight(.medium))
                .foregroundStyle(.primary)
                .lineLimit(2)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .liquidGlassCapsule()
    }

    private func bannerColor(for style: StatusBanner.Style) -> Color {
        switch style {
        case .success:
            return .green
        case .error:
            return .red
        case .info:
            return Color.accentColor
        }
    }

    private var savePresetSheet: some View {
        NavigationStack {
            Form {
                Section("Tên preset tự lưu") {
                    TextField("Ví dụ: Phim chiều ấm", text: $newPresetName)
                }
                Section {
                    Text("Toàn bộ thông số hiện tại sẽ được lưu vào mục Preset tự lưu trong tab Bộ lọc.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            .navigationTitle("Lưu preset")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Hủy") {
                        showSavePresetSheet = false
                    }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Lưu") {
                        viewModel.saveCurrentAsPreset(name: newPresetName)
                        showSavePresetSheet = false
                    }
                    .disabled(newPresetName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
        }
        .presentationDetents([.height(260)])
    }

    private var versionInfoSheet: some View {
        NavigationStack {
            List {
                Section("Thông tin ứng dụng") {
                    LabeledContent("Tên ứng dụng", value: "QuickPhotos")
                    LabeledContent("Phiên bản", value: AppVersion.fullVersion)
                    LabeledContent("Mã bản dựng", value: "\(AppVersion.buildNumber)")
                    LabeledContent("Thời điểm đóng gói", value: AppVersion.buildDate)
                }
                Section("Giao diện & Bộ máy xử lý") {
                    LabeledContent("Thiết kế giao diện", value: "Liquid Glass (iOS 26+)")
                    LabeledContent("Chế độ hiển thị", value: "Tự động theo hệ thống (Sáng / Tối)")
                    LabeledContent("Bộ biểu tượng", value: "Sáng / Tối / Clear-Tinted")
                    LabeledContent("Bộ máy ảnh", value: "Metal Live Preview + Core Image + 3D LUT")
                    LabeledContent("Tách chủ thể", value: "Apple Vision (Ngoại tuyến)")
                    LabeledContent("Làm đẹp da", value: "Mịn da, trắng sáng & bảo vệ mắt/môi")
                    LabeledContent("Tăng chất lượng AI", value: "Real-ESRGAN, GFPGAN & Gemini AI")
                    LabeledContent("Xử lý hàng loạt", value: "Sao chép & áp dụng bộ lọc nhiều ảnh")
                    LabeledContent("Phân tích & Sao lưu", value: "Tạo bộ lọc từ ảnh mẫu & Đồng bộ iCloud Drive")
                    LabeledContent("Thư viện ảnh", value: "Lưới ảnh trực tiếp (PhotoKit)")
                    LabeledContent("Hỗ trợ định dạng", value: "HEIC, JPEG, PNG")
                }
            }
            .navigationTitle("Phiên bản")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Đóng") {
                        showVersionSheet = false
                    }
                }
            }
        }
        .presentationDetents([.medium])
    }
}

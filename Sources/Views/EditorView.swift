import PhotosUI
import SwiftUI

struct EditorView: View {
    @State private var viewModel = EditorViewModel()
    @State private var selectedItem: PhotosPickerItem?
    @State private var showVersionSheet = false
    @State private var showExportOptions = false
    @State private var showSavePresetSheet = false
    @State private var newPresetName = ""

    var body: some View {
        ZStack {
            LinearGradient(
                colors: [Color(white: 0.04), Color(red: 0.05, green: 0.07, blue: 0.11)],
                startPoint: .top,
                endPoint: .bottom
            )
            .ignoresSafeArea()

            VStack(spacing: 0) {
                topGlassToolbar
                    .padding(.horizontal, 12)
                    .padding(.top, 6)
                    .padding(.bottom, 8)

                if viewModel.hasImage {
                    editorBody
                } else {
                    emptyStateView
                }
            }
        }
        .overlay(alignment: .top) {
            if let banner = viewModel.statusBanner {
                bannerView(banner)
                    .padding(.top, 64)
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
            }
        }
        .sheet(isPresented: $showVersionSheet) {
            versionInfoSheet
        }
        .sheet(isPresented: $showSavePresetSheet) {
            savePresetSheet
        }
        .confirmationDialog("Tùy chọn xuất ảnh", isPresented: $showExportOptions, titleVisibility: .visible) {
            ForEach(ExportFormat.allCases) { format in
                Button(format.title) {
                    viewModel.exportFormat = format
                    viewModel.saveEditedPhoto()
                }
            }
            Button("Hủy", role: .cancel) {}
        }
    }

    private var topGlassToolbar: some View {
        LiquidGlassGroup(spacing: 8) {
            HStack(spacing: 8) {
                HStack(spacing: 6) {
                    Text("QuickPhotos")
                        .font(.headline.weight(.semibold))
                        .foregroundStyle(.primary)

                    Button {
                        showVersionSheet = true
                    } label: {
                        Text(AppVersion.uiVersion)
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(.secondary)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                    }
                    .liquidGlassCapsule(interactive: true)
                }

                Spacer(minLength: 4)

                if viewModel.hasImage {
                    Button {
                        viewModel.undo()
                    } label: {
                        Image(systemName: "arrow.uturn.backward")
                            .font(.system(size: 14, weight: .semibold))
                            .frame(width: 30, height: 30)
                    }
                    .liquidGlassCircle(interactive: true)
                    .disabled(!viewModel.canUndo)
                    .accessibilityLabel("Hoàn tác")

                    Button {
                        viewModel.redo()
                    } label: {
                        Image(systemName: "arrow.uturn.forward")
                            .font(.system(size: 14, weight: .semibold))
                            .frame(width: 30, height: 30)
                    }
                    .liquidGlassCircle(interactive: true)
                    .disabled(!viewModel.canRedo)
                    .accessibilityLabel("Làm lại")

                    Button {
                        viewModel.toggleHistogram()
                    } label: {
                        Image(systemName: "chart.bar.xaxis")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(viewModel.showHistogram ? Color.accentColor : Color.primary)
                            .frame(width: 30, height: 30)
                    }
                    .liquidGlassCircle(tint: viewModel.showHistogram ? Color.accentColor : nil, interactive: true)
                    .accessibilityLabel("Biểu đồ RGB")

                    Button {
                        viewModel.applyAutoEnhance()
                    } label: {
                        Image(systemName: "wand.and.stars")
                            .font(.system(size: 14, weight: .semibold))
                            .frame(width: 30, height: 30)
                    }
                    .liquidGlassCircle(interactive: true)
                    .accessibilityLabel("Tự động cân bằng")

                    Button {
                        viewModel.resetAll()
                    } label: {
                        Image(systemName: "arrow.counterclockwise")
                            .font(.system(size: 14, weight: .semibold))
                            .frame(width: 30, height: 30)
                    }
                    .liquidGlassCircle(interactive: true)
                    .disabled(viewModel.parameters.isIdentity)
                    .accessibilityLabel("Đặt lại tất cả")
                }

                PhotosPicker(selection: $selectedItem, matching: .images) {
                    Image(systemName: "photo.on.rectangle")
                        .font(.system(size: 14, weight: .semibold))
                        .frame(width: 32, height: 32)
                }
                .liquidGlassCircle(interactive: true)
                .accessibilityLabel("Chọn ảnh")

                if viewModel.hasImage {
                    Button {
                        showExportOptions = true
                    } label: {
                        if viewModel.isExporting {
                            ProgressView()
                                .controlSize(.small)
                        } else {
                            Label("Lưu", systemImage: "square.and.arrow.down")
                                .font(.caption.weight(.semibold))
                        }
                    }
                    .liquidGlassButton(prominent: true, tint: Color.accentColor)
                    .controlSize(.small)
                    .disabled(viewModel.isExporting)
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 7)
            .liquidGlassCapsule()
        }
    }

    private var editorBody: some View {
        GeometryReader { geometry in
            VStack(spacing: 8) {
                ZStack(alignment: .topTrailing) {
                    ZoomableImageCanvas(
                        image: viewModel.displayedUIImage,
                        isLoading: viewModel.isLoadingPhoto,
                        isComparingOriginal: $viewModel.isComparingOriginal
                    )
                    .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
                    .overlay {
                        RoundedRectangle(cornerRadius: 20, style: .continuous)
                            .strokeBorder(Color.white.opacity(0.10), lineWidth: 0.8)
                    }

                    if viewModel.showHistogram, let histogram = viewModel.histogramData {
                        HistogramOverlayView(data: histogram)
                            .padding(12)
                    }
                }
                .padding(.horizontal, 10)
                .frame(height: geometry.size.height * 0.47)

                HStack(spacing: 6) {
                    Image(systemName: "hand.tap")
                        .font(.caption2)
                    Text("Nhấn giữ ảnh để so sánh gốc, chạm đúp thanh trượt để đặt lại")
                        .font(.caption2)
                }
                .foregroundStyle(.secondary)

                ScrollView {
                    tabContentView
                        .padding(.horizontal, 12)
                        .padding(.vertical, 10)
                }
                .liquidGlassSurface(cornerRadius: 24)
                .padding(.horizontal, 10)

                FloatingGlassMenuBar(selectedTab: $viewModel.selectedTab) { tab in
                    withAnimation(.easeOut(duration: 0.18)) {
                        viewModel.selectTab(tab)
                    }
                }
                .padding(.bottom, 6)
            }
        }
    }

    @ViewBuilder
    private var tabContentView: some View {
        switch viewModel.selectedTab {
        case .presets:
            PresetStripView(
                presets: viewModel.presets,
                thumbnails: viewModel.presetThumbnails,
                activePresetID: viewModel.activePresetID,
                intensity: $viewModel.presetIntensity,
                onSelectPreset: { preset in
                    viewModel.applyPreset(preset)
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
                }
            )

        case .light:
            VStack(spacing: 10) {
                ToneCurvePreviewView(parameters: viewModel.parameters)
                sliderList(for: .light)
            }

        case .color:
            VStack(spacing: 12) {
                sliderList(for: .color)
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
            }

        case .effects:
            sliderList(for: .effects)

        case .detail:
            sliderList(for: .detail)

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

    private func sliderList(for category: AdjustmentCategory) -> some View {
        LazyVStack(spacing: 8) {
            ForEach(AdjustmentControl.controls(in: category)) { control in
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

    private var emptyStateView: some View {
        VStack(spacing: 20) {
            Spacer()

            VStack(spacing: 16) {
                Image(systemName: "camera.aperture")
                    .font(.system(size: 50, weight: .light))
                    .foregroundStyle(Color.accentColor)
                    .padding(20)
                    .liquidGlassCircle(tint: Color.accentColor)

                VStack(spacing: 6) {
                    Text("Chỉnh ảnh chuyên sâu trên iPhone")
                        .font(.title3.weight(.semibold))
                        .foregroundStyle(.primary)

                    Text("Ánh sáng, đường cong sắc độ, trộn màu HSL, phân màu, hiệu ứng phim, cắt xoay và bộ cài đặt sẵn phong cách Liquid Glass.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                }

                PhotosPicker(selection: $selectedItem, matching: .images) {
                    Label("Chọn ảnh từ Thư viện", systemImage: "photo.on.rectangle.angled")
                        .font(.subheadline.weight(.semibold))
                        .padding(.horizontal, 14)
                        .padding(.vertical, 8)
                }
                .liquidGlassButton(prominent: true, tint: Color.accentColor)
            }
            .padding(24)
            .liquidGlassSurface(cornerRadius: 26)
            .padding(.horizontal, 20)

            Spacer()

            Text(AppVersion.fullVersion)
                .font(.caption.monospacedDigit())
                .foregroundStyle(.secondary)
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .liquidGlassCapsule()
                .padding(.bottom, 16)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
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
                Section("Tên cài đặt sẵn") {
                    TextField("Ví dụ: Phim chiều ấm", text: $newPresetName)
                }
                Section {
                    Text("Toàn bộ thông số ánh sáng, màu sắc, HSL, phân màu và hiệu ứng hiện tại sẽ được lưu lại để tái sử dụng nhanh.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            .navigationTitle("Lưu cài đặt sẵn")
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
                    LabeledContent("Bộ biểu tượng", value: "Sáng / Tối / Clear-Tinted")
                    LabeledContent("Bộ máy ảnh", value: "Core Image + Metal + 3D LUT")
                    LabeledContent("Hỗ trợ định dạng", value: "HEIC, JPEG")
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

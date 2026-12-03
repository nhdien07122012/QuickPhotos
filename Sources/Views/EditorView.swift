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
                                emptyStateView
                            }
                        }
                        .background(
                            LinearGradient(
                                colors: [Color(white: 0.04), Color(red: 0.05, green: 0.07, blue: 0.11)],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                            .ignoresSafeArea()
                        )
                        .navigationTitle(viewModel.hasImage ? "" : "QuickPhotos")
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

    @ToolbarContentBuilder
    private var editorToolbarContent: some ToolbarContent {
        if viewModel.hasImage {
            ToolbarItemGroup(placement: .topBarLeading) {
                PhotosPicker(selection: $selectedItem, matching: .images) {
                    Image(systemName: "photo.on.rectangle")
                }
                .accessibilityLabel("Chọn ảnh")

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
            ToolbarItem(placement: .topBarTrailing) {
                Button(AppVersion.uiVersion) {
                    showVersionSheet = true
                }
            }
        }
    }

    private func editorContent(for tab: EditorTab) -> some View {
        GeometryReader { geometry in
            VStack(spacing: 8) {
                ZStack(alignment: .topTrailing) {
                    ZoomableImageCanvas(
                        image: viewModel.displayedUIImage,
                        isLoading: viewModel.isLoadingPhoto,
                        isComparingOriginal: $viewModel.isComparingOriginal
                    )
                    .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                    .overlay {
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .strokeBorder(Color.white.opacity(0.10), lineWidth: 0.8)
                    }

                    if viewModel.showHistogram, let histogram = viewModel.histogramData {
                        HistogramOverlayView(data: histogram)
                            .padding(10)
                    }
                }
                .padding(.horizontal, 12)
                .frame(height: max(220, geometry.size.height * 0.50))

                HStack(spacing: 6) {
                    Image(systemName: "hand.tap")
                        .font(.caption2)
                    Text("Giữ ảnh xem gốc · Chạm đúp thanh trượt để đặt lại")
                        .font(.caption2)
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)
                }
                .foregroundStyle(.secondary)
                .padding(.horizontal, 12)

                ScrollView {
                    tabContentView(for: tab)
                        .padding(.horizontal, 12)
                        .padding(.top, 4)
                        .padding(.bottom, 24)
                }
            }
            .padding(.top, 4)
        }
    }

    @ViewBuilder
    private func tabContentView(for tab: EditorTab) -> some View {
        switch tab {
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
            VStack(alignment: .leading, spacing: 14) {
                Label("Hiệu ứng", systemImage: "camera.filters")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.primary)
                sliderList(for: .effects)

                Label("Chi tiết", systemImage: "camera.aperture")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.primary)
                    .padding(.top, 4)
                sliderList(for: .detail)
            }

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
                    .font(.system(size: 46, weight: .light))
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
            .background(
                RoundedRectangle(cornerRadius: 24, style: .continuous)
                    .fill(Color(white: 0.11).opacity(0.92))
                    .overlay {
                        RoundedRectangle(cornerRadius: 24, style: .continuous)
                            .strokeBorder(Color.white.opacity(0.08), lineWidth: 0.8)
                    }
            )
            .padding(.horizontal, 20)

            Spacer()

            Text(AppVersion.fullVersion)
                .font(.caption.monospacedDigit())
                .foregroundStyle(.secondary)
                .padding(.bottom, 12)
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

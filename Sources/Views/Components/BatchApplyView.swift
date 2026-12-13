import PhotosUI
import SwiftUI

struct BatchApplyView: View {
    @Environment(\.dismiss) private var dismiss

    let sourceParameters: EditParameters
    let activePresetName: String?
    let defaultFormat: ExportFormat
    let exportQuality: Double
    let onCompleted: (BatchProcessResult) -> Void

    @State private var copyOptions = BatchCopyOptions()
    @State private var selectedItems: [PhotosPickerItem] = []
    @State private var selectedFormat: ExportFormat = .heic
    @State private var previewThumbnails: [UIImage] = []
    @State private var isLoadingPreviews = false

    @State private var isRunning = false
    @State private var completedCount = 0
    @State private var totalCount = 0
    @State private var statusText = ""
    @State private var errorMessage: String?
    @State private var lastResult: BatchProcessResult?
    @State private var batchTask: Task<Void, Never>?

    private var effectiveParameters: EditParameters {
        sourceParameters.filtered(with: copyOptions)
    }

    private var previewRefreshKey: String {
        "\(selectedItems.count)-\(copyOptions.includeColorAndTone)-\(copyOptions.includeBackground)-\(copyOptions.includeCrop)"
    }

    private var progressFraction: Double {
        guard totalCount > 0 else { return 0 }
        return min(max(Double(completedCount) / Double(totalCount), 0), 1)
    }

    init(
        sourceParameters: EditParameters,
        activePresetName: String?,
        defaultFormat: ExportFormat,
        exportQuality: Double,
        onCompleted: @escaping (BatchProcessResult) -> Void
    ) {
        self.sourceParameters = sourceParameters
        self.activePresetName = activePresetName
        self.defaultFormat = defaultFormat
        self.exportQuality = exportQuality
        self.onCompleted = onCompleted
        _selectedFormat = State(initialValue: defaultFormat)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 12) {
                    filterSummaryCard
                    photoSelectionCard
                    exportFormatCard
                    actionCard
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 12)
            }
            .background(AppTheme.screenBackground.ignoresSafeArea())
            .navigationTitle("Áp dụng cho nhiều ảnh")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Đóng") {
                        dismiss()
                    }
                    .disabled(isRunning)
                }
            }
        }
        .interactiveDismissDisabled(isRunning)
        .task(id: previewRefreshKey) {
            await generatePreviewThumbnails()
        }
        .onChange(of: selectedItems.count) { _, _ in
            lastResult = nil
            errorMessage = nil
        }
        .onChange(of: copyOptions.includeBackground) { _, includeBG in
            if includeBG && sourceParameters.background.mode == .transparent {
                selectedFormat = .png
            }
        }
    }

    // MARK: - Cards

    private var filterSummaryCard: some View {
        let tags = sourceParameters.activeSummaryTags
        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                Label("Bộ lọc đang sao chép", systemImage: "camera.filters")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.primary)

                Spacer()

                if let activePresetName, !activePresetName.isEmpty {
                    Text(activePresetName)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(Color.accentColor)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 4)
                        .liquidGlassCapsule(tint: Color.accentColor)
                }
            }

            if tags.isEmpty {
                Label("Ảnh hiện tại chưa có chỉnh sửa nào để sao chép.", systemImage: "exclamationmark.triangle")
                    .font(.caption)
                    .foregroundStyle(.orange)
            } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        ForEach(tags, id: \.self) { tag in
                            Text(tag)
                                .font(.caption2.weight(.semibold))
                                .foregroundStyle(.primary)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 5)
                                .background(
                                    Capsule()
                                        .fill(AppTheme.dialFill)
                                )
                        }
                    }
                }
            }

            Divider()

            VStack(spacing: 8) {
                Toggle("Ánh sáng, màu sắc & hiệu ứng", isOn: $copyOptions.includeColorAndTone)
                    .font(.caption.weight(.medium))
                    .tint(Color.accentColor)
                    .disabled(isRunning || !sourceParameters.hasColorOrToneEdits)

                if sourceParameters.background.isActive {
                    Toggle("Tách nền / Xóa phông", isOn: $copyOptions.includeBackground)
                        .font(.caption.weight(.medium))
                        .tint(Color.accentColor)
                        .disabled(isRunning)
                }

                if !sourceParameters.crop.isIdentity {
                    Toggle("Cắt xén & Xoay", isOn: $copyOptions.includeCrop)
                        .font(.caption.weight(.medium))
                        .tint(Color.accentColor)
                        .disabled(isRunning)
                }
            }
        }
        .padding(12)
        .background(AppTheme.cardSurface(cornerRadius: 16))
    }

    private var photoSelectionCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Label("Ảnh cần áp dụng (\(selectedItems.count))", systemImage: "photo.stack")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.primary)

                Spacer()

                if !selectedItems.isEmpty && !isRunning {
                    Button("Xóa chọn", role: .destructive) {
                        selectedItems.removeAll()
                        previewThumbnails.removeAll()
                        lastResult = nil
                    }
                    .font(.caption.weight(.semibold))
                }
            }

            PhotosPicker(
                selection: $selectedItems,
                maxSelectionCount: 50,
                matching: .images
            ) {
                Label(
                    selectedItems.isEmpty ? "Chọn nhiều ảnh từ Thư viện" : "Đổi danh sách ảnh",
                    systemImage: "photo.on.rectangle.angled"
                )
                .font(.subheadline.weight(.semibold))
                .frame(maxWidth: .infinity)
                .padding(.vertical, 8)
            }
            .liquidGlassButton(prominent: selectedItems.isEmpty, tint: Color.accentColor)
            .disabled(isRunning)

            if !selectedItems.isEmpty {
                if isLoadingPreviews && previewThumbnails.isEmpty {
                    HStack(spacing: 8) {
                        ProgressView()
                            .controlSize(.small)
                        Text("Đang tạo xem trước bộ lọc...")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    .padding(.vertical, 4)
                } else if !previewThumbnails.isEmpty {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(Array(previewThumbnails.enumerated()), id: \.offset) { _, image in
                                Image(uiImage: image)
                                    .resizable()
                                    .scaledToFill()
                                    .frame(width: 72, height: 72)
                                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                                    .overlay {
                                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                                            .strokeBorder(AppTheme.cardBorder, lineWidth: 0.8)
                                    }
                            }

                            if selectedItems.count > 12 {
                                VStack(spacing: 4) {
                                    Text("+\(selectedItems.count - 12)")
                                        .font(.subheadline.monospacedDigit().weight(.semibold))
                                        .foregroundStyle(Color.accentColor)
                                    Text("ảnh khác")
                                        .font(.caption2)
                                        .foregroundStyle(.secondary)
                                }
                                .frame(width: 72, height: 72)
                                .background(
                                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                                        .fill(AppTheme.dialFill)
                                )
                            }
                        }
                    }
                }
            } else {
                Text("Chọn tối đa 50 ảnh trong Thư viện để xem trước và áp dụng cùng bộ lọc này.")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(12)
        .background(AppTheme.cardSurface(cornerRadius: 16))
    }

    private var exportFormatCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Label("Định dạng lưu", systemImage: "doc.badge.gearshape")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.primary)

                Spacer()

                Picker("Định dạng lưu", selection: $selectedFormat) {
                    ForEach(ExportFormat.allCases) { format in
                        Text(format.rawValue.uppercased()).tag(format)
                    }
                }
                .pickerStyle(.segmented)
                .frame(width: 190)
                .disabled(isRunning)
            }

            Text("Giữ nguyên metadata EXIF/GPS gốc của từng ảnh. Mỗi ảnh đã chỉnh được lưu thành bản mới trong Thư viện ảnh.")
                .font(.caption2)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(12)
        .background(AppTheme.cardSurface(cornerRadius: 16))
    }

    private var actionCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            if isRunning {
                HStack {
                    Text(statusText.isEmpty ? "Đang xử lý hàng loạt..." : statusText)
                        .font(.caption.weight(.medium))
                        .foregroundStyle(.primary)
                    Spacer()
                    Text("\(Int((progressFraction * 100).rounded()))%")
                        .font(.caption.monospacedDigit().weight(.semibold))
                        .foregroundStyle(Color.accentColor)
                }

                ProgressView(value: progressFraction)
                    .tint(Color.accentColor)

                Button(role: .destructive) {
                    batchTask?.cancel()
                } label: {
                    Label("Hủy xử lý", systemImage: "xmark.circle")
                        .font(.subheadline.weight(.semibold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 6)
                }
                .liquidGlassButton(prominent: false, tint: .red)
            } else if let result = lastResult {
                let allGood = result.failed == 0 && !result.wasCancelled
                HStack(spacing: 8) {
                    Image(systemName: allGood ? "checkmark.seal.fill" : "exclamationmark.triangle.fill")
                        .foregroundStyle(allGood ? .green : .orange)
                    Text(resultSummaryText(for: result))
                        .font(.caption.weight(.medium))
                        .foregroundStyle(.primary)
                        .fixedSize(horizontal: false, vertical: true)
                }

                HStack(spacing: 10) {
                    Button {
                        lastResult = nil
                        selectedItems.removeAll()
                        previewThumbnails.removeAll()
                    } label: {
                        Text("Chọn lô ảnh khác")
                            .font(.subheadline.weight(.semibold))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 6)
                    }
                    .liquidGlassButton(prominent: false, tint: Color.accentColor)

                    Button {
                        dismiss()
                    } label: {
                        Text("Đóng")
                            .font(.subheadline.weight(.semibold))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 6)
                    }
                    .liquidGlassButton(prominent: true, tint: Color.accentColor)
                }
            } else {
                if let errorMessage {
                    Label(errorMessage, systemImage: "exclamationmark.triangle")
                        .font(.caption)
                        .foregroundStyle(.red)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Button {
                    startBatchProcessing()
                } label: {
                    Label(
                        "Áp dụng & Lưu \(selectedItems.count) ảnh",
                        systemImage: "square.and.arrow.down.on.square.fill"
                    )
                    .font(.subheadline.weight(.semibold))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 8)
                }
                .liquidGlassButton(prominent: true, tint: Color.accentColor)
                .disabled(selectedItems.isEmpty || !copyOptions.hasAnySelection || effectiveParameters.isIdentity)
            }
        }
        .padding(12)
        .background(AppTheme.cardSurface(cornerRadius: 16))
    }

    // MARK: - Helpers

    private func resultSummaryText(for result: BatchProcessResult) -> String {
        if result.wasCancelled {
            return "Đã hủy giữa chừng. Đã lưu \(result.succeeded)/\(result.total) ảnh vào Thư viện ảnh."
        }
        if result.failed > 0 {
            return "Đã áp dụng bộ lọc và lưu \(result.succeeded)/\(result.total) ảnh (\(result.failed) ảnh lỗi)."
        }
        return "Đã áp dụng bộ lọc và lưu \(result.succeeded)/\(result.total) ảnh vào Thư viện ảnh."
    }

    private func generatePreviewThumbnails() async {
        guard !selectedItems.isEmpty else {
            previewThumbnails = []
            return
        }

        isLoadingPreviews = true
        let sampleItems = Array(selectedItems.prefix(12))
        let params = effectiveParameters
        var rendered: [UIImage] = []

        for item in sampleItems {
            if Task.isCancelled { break }
            guard let data = try? await item.loadTransferable(type: Data.self) else { continue }
            if Task.isCancelled { break }
            let thumb = await Task.detached(priority: .utility) {
                BatchEditProcessor.renderPreviewThumbnail(from: data, parameters: params)
            }.value
            if let thumb {
                rendered.append(thumb)
            }
        }

        if !Task.isCancelled {
            previewThumbnails = rendered
        }
        isLoadingPreviews = false
    }

    private func startBatchProcessing() {
        guard !selectedItems.isEmpty, !isRunning else { return }
        let items = selectedItems
        let params = effectiveParameters
        let format = selectedFormat
        let quality = exportQuality

        isRunning = true
        completedCount = 0
        totalCount = items.count
        statusText = "Đang chuẩn bị \(items.count) ảnh..."
        errorMessage = nil
        lastResult = nil

        batchTask?.cancel()
        batchTask = Task {
            do {
                let result = try await BatchEditProcessor.shared.processAndSave(
                    items: items,
                    parameters: params,
                    format: format,
                    quality: quality
                ) { done, total, text in
                    Task { @MainActor in
                        self.completedCount = done
                        self.totalCount = total
                        self.statusText = text
                    }
                }

                isRunning = false
                lastResult = result
                statusText = ""
                onCompleted(result)
            } catch {
                isRunning = false
                statusText = ""
                errorMessage = error.localizedDescription
            }
        }
    }
}

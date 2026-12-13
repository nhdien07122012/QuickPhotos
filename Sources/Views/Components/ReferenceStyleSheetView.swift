import PhotosUI
import SwiftUI

struct ReferenceStyleSheetView: View {
    @Environment(\.dismiss) private var dismiss

    let currentPreviewProxy: CIImage?
    let hasActiveImage: Bool
    let onSavePreset: (_ name: String, _ parameters: EditParameters, _ applyImmediately: Bool) -> Void

    @State private var selectedItem: PhotosPickerItem?
    @State private var referenceThumbnail: UIImage?
    @State private var report: StyleAnalysisReport?
    @State private var previewImage: UIImage?
    @State private var isAnalyzing = false
    @State private var errorMessage: String?

    @State private var matchStrength: Double = 1.0
    @State private var presetName = ""

    private var adjustedParameters: EditParameters? {
        guard let report else { return nil }
        return report.parameters.interpolated(amount: matchStrength)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 12) {
                    referencePickerCard

                    if isAnalyzing {
                        analyzingCard
                    } else if let errorMessage {
                        errorCard(errorMessage)
                    } else if let report {
                        analysisSummaryCard(report)
                        if hasActiveImage && currentPreviewProxy != nil {
                            livePreviewCard
                        }
                        savePresetCard
                    }
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 12)
            }
            .background(AppTheme.screenBackground.ignoresSafeArea())
            .navigationTitle("Tạo bộ lọc từ ảnh mẫu")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Đóng") {
                        dismiss()
                    }
                }
            }
        }
        .onChange(of: selectedItem) { _, newItem in
            guard let newItem else { return }
            analyzeSelectedItem(newItem)
        }
        .task(id: matchStrength) {
            updateLivePreview()
        }
    }

    // MARK: - Cards

    private var referencePickerCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label("Chọn ảnh mẫu", systemImage: "wand.and.rays")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.primary)

            Text("Ứng dụng sẽ phân tích ánh sáng, tương phản, cân bằng trắng, phai màu phim và dải màu của ảnh mẫu để dựng thành công thức bộ lọc gần giống nhất.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            if let referenceThumbnail {
                HStack(spacing: 12) {
                    Image(uiImage: referenceThumbnail)
                        .resizable()
                        .scaledToFill()
                        .frame(width: 84, height: 84)
                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                        .overlay {
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .strokeBorder(AppTheme.cardBorder, lineWidth: 0.8)
                        }

                    VStack(alignment: .leading, spacing: 8) {
                        Text("Đã nạp ảnh mẫu")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.primary)

                        PhotosPicker(selection: $selectedItem, matching: .images) {
                            Label("Chọn ảnh mẫu khác", systemImage: "photo.on.rectangle")
                                .font(.caption.weight(.semibold))
                        }
                        .liquidGlassButton(prominent: false, tint: Color.accentColor)
                        .controlSize(.small)
                    }
                    Spacer()
                }
            } else {
                PhotosPicker(selection: $selectedItem, matching: .images) {
                    Label("Tải lên ảnh mẫu từ Thư viện", systemImage: "photo.on.rectangle.angled")
                        .font(.subheadline.weight(.semibold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 8)
                }
                .liquidGlassButton(prominent: true, tint: Color.accentColor)
            }
        }
        .padding(12)
        .background(AppTheme.cardSurface(cornerRadius: 16))
    }

    private var analyzingCard: some View {
        HStack(spacing: 10) {
            ProgressView()
            Text("Đang phân tích tông màu và ánh sáng của ảnh mẫu...")
                .font(.caption.weight(.medium))
                .foregroundStyle(.secondary)
            Spacer()
        }
        .padding(14)
        .background(AppTheme.cardSurface(cornerRadius: 16))
    }

    private func errorCard(_ message: String) -> some View {
        Label(message, systemImage: "exclamationmark.triangle")
            .font(.caption)
            .foregroundStyle(.red)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(12)
            .background(AppTheme.cardSurface(cornerRadius: 16))
    }

    private func analysisSummaryCard(_ report: StyleAnalysisReport) -> some View {
        let tags = (adjustedParameters ?? report.parameters).activeSummaryTags
        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                Label("Kết quả phân tích", systemImage: "paintpalette")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.primary)

                Spacer()

                if !report.palette.isEmpty {
                    HStack(spacing: 6) {
                        ForEach(Array(report.palette.enumerated()), id: \.offset) { _, swatch in
                            Circle()
                                .fill(Color(red: swatch.red, green: swatch.green, blue: swatch.blue))
                                .frame(width: 18, height: 18)
                                .overlay {
                                    Circle()
                                        .strokeBorder(AppTheme.cardBorder, lineWidth: 0.8)
                                }
                        }
                    }
                }
            }

            Text(report.styleSummary)
                .font(.caption)
                .foregroundStyle(.primary)
                .fixedSize(horizontal: false, vertical: true)

            if !report.metrics.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(report.metrics) { metric in
                            VStack(alignment: .leading, spacing: 2) {
                                Text(metric.title)
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                                Text(metric.valueText)
                                    .font(.caption.monospacedDigit().weight(.semibold))
                                    .foregroundStyle(Color.accentColor)
                            }
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .background(
                                RoundedRectangle(cornerRadius: 10, style: .continuous)
                                    .fill(AppTheme.dialFill)
                            )
                        }
                    }
                }
            }

            if !tags.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        ForEach(tags, id: \.self) { tag in
                            Text(tag)
                                .font(.caption2.weight(.medium))
                                .foregroundStyle(.secondary)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 4)
                                .background(
                                    Capsule()
                                        .fill(AppTheme.dialFill)
                                )
                        }
                    }
                }
            }
        }
        .padding(12)
        .background(AppTheme.cardSurface(cornerRadius: 16))
    }

    private var livePreviewCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label("Xem trước trên ảnh hiện tại", systemImage: "eye")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.primary)

            if let previewImage {
                Image(uiImage: previewImage)
                    .resizable()
                    .scaledToFit()
                    .frame(maxWidth: .infinity)
                    .frame(maxHeight: 220)
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .overlay {
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .strokeBorder(AppTheme.cardBorder, lineWidth: 0.8)
                    }
            }

            VStack(spacing: 4) {
                HStack {
                    Text("Cường độ khớp màu")
                        .font(.caption.weight(.medium))
                        .foregroundStyle(.secondary)
                    Spacer()
                    Text("\(Int((matchStrength * 100).rounded()))%")
                        .font(.caption.monospacedDigit().weight(.semibold))
                        .foregroundStyle(Color.accentColor)
                }
                Slider(value: $matchStrength, in: 0.3...1.0)
                    .tint(Color.accentColor)
            }
        }
        .padding(12)
        .background(AppTheme.cardSurface(cornerRadius: 16))
    }

    private var savePresetCard: some View {
        let trimmedName = presetName.trimmingCharacters(in: .whitespacesAndNewlines)
        return VStack(alignment: .leading, spacing: 10) {
            Label("Lưu thành Preset tự lưu", systemImage: "bookmark.fill")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.primary)

            TextField("Tên bộ lọc mới", text: $presetName)
                .font(.subheadline)
                .padding(.horizontal, 10)
                .padding(.vertical, 9)
                .background(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(AppTheme.dialFill)
                )

            if hasActiveImage {
                Button {
                    guard let params = adjustedParameters, !trimmedName.isEmpty else { return }
                    onSavePreset(trimmedName, params, true)
                    dismiss()
                } label: {
                    Label("Lưu & Áp dụng ngay", systemImage: "checkmark.circle.fill")
                        .font(.subheadline.weight(.semibold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 8)
                }
                .liquidGlassButton(prominent: true, tint: Color.accentColor)
                .disabled(trimmedName.isEmpty || adjustedParameters == nil)
            }

            Button {
                guard let params = adjustedParameters, !trimmedName.isEmpty else { return }
                onSavePreset(trimmedName, params, false)
                dismiss()
            } label: {
                Label("Lưu vào Preset tự lưu", systemImage: "square.and.arrow.down")
                    .font(.subheadline.weight(.semibold))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 8)
            }
            .liquidGlassButton(prominent: !hasActiveImage, tint: Color.accentColor)
            .disabled(trimmedName.isEmpty || adjustedParameters == nil)
        }
        .padding(12)
        .background(AppTheme.cardSurface(cornerRadius: 16))
    }

    // MARK: - Actions

    private func analyzeSelectedItem(_ item: PhotosPickerItem) {
        isAnalyzing = true
        errorMessage = nil
        report = nil
        previewImage = nil
        matchStrength = 1.0

        Task {
            guard let data = try? await item.loadTransferable(type: Data.self) else {
                isAnalyzing = false
                errorMessage = "Không thể đọc dữ liệu ảnh mẫu đã chọn."
                return
            }

            let thumb = await Task.detached(priority: .userInitiated) {
                guard let ci = PhotoEditorEngine.shared.makeSourceCIImage(from: data) else { return UIImage(data: data) }
                let proxy = PhotoEditorEngine.shared.makeProxyImage(from: ci, maxDimension: 360)
                return PhotoEditorEngine.shared.renderUIImage(from: proxy, parameters: .identity)
            }.value

            let analyzed = await Task.detached(priority: .userInitiated) {
                ReferenceStyleAnalyzer.shared.analyze(data: data)
            }.value

            referenceThumbnail = thumb
            isAnalyzing = false

            guard let analyzed else {
                errorMessage = "Không thể phân tích màu sắc từ ảnh mẫu này."
                return
            }

            report = analyzed
            presetName = analyzed.suggestedName
            updateLivePreview()
        }
    }

    private func updateLivePreview() {
        guard let proxy = currentPreviewProxy, let params = adjustedParameters else {
            previewImage = nil
            return
        }
        Task.detached(priority: .userInitiated) {
            let scaled = PhotoEditorEngine.shared.makeProxyImage(from: proxy, maxDimension: 480)
            let rendered = PhotoEditorEngine.shared.renderUIImage(from: scaled, parameters: params)
            await MainActor.run {
                self.previewImage = rendered
            }
        }
    }
}

import SwiftUI

struct PresetStripView: View {
    let builtInPresets: [PhotoPreset]
    let userPresets: [PhotoPreset]
    let thumbnails: [UUID: UIImage]
    let activePresetID: UUID?
    @Binding var intensity: Double
    let onSelectPreset: (PhotoPreset) -> Void
    let onIntensityChanged: (Double) -> Void
    let onRequestSavePreset: () -> Void
    let onDeletePreset: (PhotoPreset) -> Void
    let canCopyCurrentEdits: Bool
    let hasCopiedParameters: Bool
    let onCopyEdits: () -> Void
    let onPasteEdits: () -> Void
    let onOpenBatchApply: () -> Void
    let onOpenReferenceAnalyzer: () -> Void
    let onOpenBackupSync: () -> Void

    var body: some View {
        VStack(spacing: 14) {
            // 0. Lối tắt công cụ bộ lọc nhanh (luôn thấy ngay ở đầu tab)
            HStack(spacing: 8) {
                Button(action: onOpenReferenceAnalyzer) {
                    Label("Từ ảnh mẫu", systemImage: "wand.and.rays")
                        .font(.caption.weight(.semibold))
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 6)
                }
                .liquidGlassButton(prominent: false, tint: Color.accentColor)

                Button(action: onOpenBatchApply) {
                    Label("Nhiều ảnh", systemImage: "photo.stack")
                        .font(.caption.weight(.semibold))
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 6)
                }
                .liquidGlassButton(prominent: false, tint: Color.accentColor)
                .disabled(!canCopyCurrentEdits)

                Button(action: onOpenBackupSync) {
                    Label("Sao lưu Drive", systemImage: "icloud.and.arrow.up")
                        .font(.caption.weight(.semibold))
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 6)
                }
                .liquidGlassButton(prominent: false, tint: Color.accentColor)
            }
            .padding(10)
            .background(cardSurface)

            // 1. Phần trên: Bộ lọc có sẵn
            VStack(alignment: .leading, spacing: 10) {
                Label("Bộ lọc có sẵn", systemImage: "camera.filters")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.primary)

                presetCarousel(items: builtInPresets, allowDelete: false)
            }
            .padding(12)
            .background(cardSurface)

            // 2. Phần dưới: Khu vực riêng cho Preset tự lưu
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Label("Preset tự lưu (\(userPresets.count))", systemImage: "bookmark")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.primary)

                    Spacer()

                    Button(action: onRequestSavePreset) {
                        Label("Lưu mới", systemImage: "plus")
                            .font(.caption.weight(.semibold))
                    }
                    .liquidGlassButton(prominent: false, tint: Color.accentColor)
                    .controlSize(.small)
                }

                if userPresets.isEmpty {
                    HStack(spacing: 10) {
                        Image(systemName: "square.and.arrow.down.on.square")
                            .font(.title3)
                            .foregroundStyle(.secondary)
                        Text("Chưa có preset tự lưu. Chỉnh ảnh theo ý thích rồi nhấn \"Lưu mới\" để tạo bộ màu riêng.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.vertical, 8)
                } else {
                    presetCarousel(items: userPresets, allowDelete: true)
                }
            }
            .padding(12)
            .background(cardSurface)

            // 3. Thanh cường độ khi đang chọn một bộ lọc hoặc preset
            if activePresetID != nil {
                VStack(spacing: 4) {
                    HStack {
                        Text("Cường độ bộ lọc")
                            .font(.caption.weight(.medium))
                            .foregroundStyle(.secondary)
                        Spacer()
                        Text("\(Int((intensity * 100).rounded()))%")
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(Color.accentColor)
                    }
                    Slider(
                        value: Binding(
                            get: { intensity },
                            set: { onIntensityChanged($0) }
                        ),
                        in: 0.0...1.0
                    )
                    .tint(Color.accentColor)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(cardSurface)
            }

            // 4. Sao chép bộ lọc & Áp dụng hàng loạt cho nhiều ảnh
            VStack(alignment: .leading, spacing: 10) {
                Label("Sao chép & Áp dụng nhiều ảnh", systemImage: "photo.stack")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.primary)

                HStack(spacing: 8) {
                    Button(action: onCopyEdits) {
                        Label("Sao chép bộ lọc", systemImage: "doc.on.doc")
                            .font(.caption.weight(.semibold))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 6)
                    }
                    .liquidGlassButton(prominent: false, tint: Color.accentColor)
                    .disabled(!canCopyCurrentEdits)

                    Button(action: onPasteEdits) {
                        Label("Dán bộ lọc", systemImage: "doc.on.clipboard")
                            .font(.caption.weight(.semibold))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 6)
                    }
                    .liquidGlassButton(prominent: false, tint: Color.accentColor)
                    .disabled(!hasCopiedParameters)
                }

                Button(action: onOpenBatchApply) {
                    Label("Áp dụng bộ lọc này cho nhiều ảnh", systemImage: "photo.stack.fill")
                        .font(.subheadline.weight(.semibold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 8)
                }
                .liquidGlassButton(prominent: true, tint: Color.accentColor)
                .disabled(!canCopyCurrentEdits)

                Text("Sao chép bộ lọc sang ảnh tiếp theo hoặc chọn cùng lúc nhiều ảnh trong Thư viện để áp dụng chung một công thức.")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(12)
            .background(cardSurface)
        }
    }

    private func presetCarousel(items: [PhotoPreset], allowDelete: Bool) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 10) {
                ForEach(items) { preset in
                    let isSelected = activePresetID == preset.id
                    VStack(spacing: 6) {
                        ZStack(alignment: .topTrailing) {
                            Group {
                                if let thumb = thumbnails[preset.id] {
                                    Image(uiImage: thumb)
                                        .resizable()
                                        .scaledToFill()
                                } else {
                                    Rectangle()
                                        .fill(AppTheme.dialFill)
                                        .overlay {
                                            Image(systemName: "photo")
                                                .foregroundStyle(.secondary)
                                        }
                                }
                            }
                            .frame(width: 68, height: 68)
                            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                            .overlay {
                                RoundedRectangle(cornerRadius: 12, style: .continuous)
                                    .stroke(isSelected ? Color.accentColor : AppTheme.cardBorder, lineWidth: isSelected ? 2.2 : 0.8)
                            }

                            if allowDelete && !preset.isBuiltIn {
                                Button {
                                    onDeletePreset(preset)
                                } label: {
                                    Image(systemName: "xmark.circle.fill")
                                        .font(.system(size: 16))
                                        .foregroundStyle(.white, Color.black.opacity(0.75))
                                }
                                .offset(x: 4, y: -4)
                            }
                        }

                        Text(preset.name)
                            .font(.caption2.weight(isSelected ? .semibold : .regular))
                            .foregroundStyle(isSelected ? Color.accentColor : Color.primary)
                            .lineLimit(1)
                            .frame(width: 72)
                    }
                    .contentShape(Rectangle())
                    .onTapGesture {
                        onSelectPreset(preset)
                    }
                }
            }
            .padding(.vertical, 2)
        }
    }

    private var cardSurface: some View {
        AppTheme.cardSurface(cornerRadius: 16)
    }
}

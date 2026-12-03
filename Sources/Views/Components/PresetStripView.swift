import SwiftUI

struct PresetStripView: View {
    let presets: [PhotoPreset]
    let thumbnails: [UUID: UIImage]
    let activePresetID: UUID?
    @Binding var intensity: Double
    let onSelectPreset: (PhotoPreset) -> Void
    let onIntensityChanged: (Double) -> Void
    let onRequestSavePreset: () -> Void
    let onDeletePreset: (PhotoPreset) -> Void

    var body: some View {
        VStack(spacing: 12) {
            HStack {
                Label("Cài đặt sẵn", systemImage: "wand.and.rays")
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

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 10) {
                    ForEach(presets) { preset in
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
                                            .fill(Color(white: 0.16))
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
                                        .stroke(isSelected ? Color.accentColor : Color.white.opacity(0.18), lineWidth: isSelected ? 2.2 : 0.8)
                                }

                                if !preset.isBuiltIn {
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

            if activePresetID != nil {
                VStack(spacing: 4) {
                    HStack {
                        Text("Cường độ")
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
                .background(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .fill(Color(white: 0.12).opacity(0.92))
                        .overlay {
                            RoundedRectangle(cornerRadius: 14, style: .continuous)
                                .strokeBorder(Color.white.opacity(0.08), lineWidth: 0.8)
                        }
                )
            }
        }
    }
}

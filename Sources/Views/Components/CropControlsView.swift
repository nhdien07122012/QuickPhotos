import SwiftUI

struct CropControlsView: View {
    let crop: CropTransform
    let onEditingChanged: (Bool) -> Void
    let onSelectRatio: (CropAspectRatio) -> Void
    let onStraighten: (Double) -> Void
    let onRotateLeft: () -> Void
    let onRotateRight: () -> Void
    let onFlipHorizontal: () -> Void
    let onFlipVertical: () -> Void
    let onResetCrop: () -> Void

    var body: some View {
        VStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Label("Tỷ lệ khung hình", systemImage: "aspectratio")
                        .font(.subheadline.weight(.semibold))
                    Spacer()
                    Button("Đặt lại cắt xoay") {
                        onResetCrop()
                    }
                    .font(.caption.weight(.medium))
                    .disabled(crop.isIdentity)
                }

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(CropAspectRatio.allCases) { ratio in
                            let isSelected = crop.aspectRatio == ratio
                            Button {
                                onSelectRatio(ratio)
                            } label: {
                                Text(ratio.title)
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(isSelected ? Color.white : Color.secondary)
                                    .padding(.horizontal, 14)
                                    .padding(.vertical, 8)
                            }
                            .liquidGlassCapsule(
                                tint: isSelected ? Color.accentColor : nil,
                                interactive: true
                            )
                        }
                    }
                }
            }

            VStack(spacing: 4) {
                HStack {
                    Label("Cân bằng góc nghiêng", systemImage: "level")
                        .font(.caption.weight(.medium))
                        .foregroundStyle(.secondary)
                    Spacer()
                    Text(String(format: "%+.1f°", crop.straightenDegrees))
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(abs(crop.straightenDegrees) > 0.05 ? Color.accentColor : .secondary)
                }
                Slider(
                    value: Binding(
                        get: { crop.straightenDegrees },
                        set: { onStraighten($0) }
                    ),
                    in: -45.0...45.0,
                    onEditingChanged: onEditingChanged
                )
                .tint(Color.accentColor)
                .onTapGesture(count: 2) {
                    onStraighten(0.0)
                }
            }
            .padding(12)
            .background(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(Color(white: 0.12).opacity(0.92))
                    .overlay {
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .strokeBorder(Color.white.opacity(0.08), lineWidth: 0.8)
                    }
            )

            LiquidGlassGroup(spacing: 10) {
                HStack(spacing: 10) {
                    transformButton(title: "Xoay trái", symbol: "rotate.left", action: onRotateLeft)
                    transformButton(title: "Xoay phải", symbol: "rotate.right", action: onRotateRight)
                    transformButton(title: "Lật ngang", symbol: "arrow.left.and.right.righttriangle.left.righttriangle.right", active: crop.flipHorizontal, action: onFlipHorizontal)
                    transformButton(title: "Lật dọc", symbol: "arrow.up.and.down.righttriangle.up.righttriangle.down", active: crop.flipVertical, action: onFlipVertical)
                }
            }
        }
    }

    private func transformButton(title: String, symbol: String, active: Bool = false, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 5) {
                Image(systemName: symbol)
                    .font(.system(size: 16, weight: .medium))
                Text(title)
                    .font(.caption2.weight(.medium))
                    .lineLimit(1)
            }
            .foregroundStyle(active ? Color.accentColor : Color.primary)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 10)
        }
        .liquidGlassSurface(cornerRadius: 14, tint: active ? Color.accentColor : nil, interactive: true)
    }
}

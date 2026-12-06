import SwiftUI

struct EnhancePanelView: View {
    let enhance: PhotoEnhanceParameters
    let originalSize: CGSize?
    let onSelectPreset: (EnhancePresetLevel) -> Void
    let onEditingChanged: (Bool) -> Void
    let onUpdate: ((inout PhotoEnhanceParameters) -> Void) -> Void
    let onReset: () -> Void

    var body: some View {
        VStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Label("Tăng chất lượng & Làm nét", systemImage: "sparkles.rectangle.stack")
                        .font(.subheadline.weight(.semibold))
                    Spacer()
                    Button("Đặt lại") {
                        onReset()
                    }
                    .font(.caption.weight(.medium))
                    .disabled(enhance.isIdentity)
                }

                LiquidGlassGroup(spacing: 8) {
                    HStack(spacing: 8) {
                        ForEach(EnhancePresetLevel.allCases) { level in
                            let isSelected = enhance.matchedPreset == level && (level != .off || enhance.isIdentity)
                            Button {
                                onSelectPreset(level)
                            } label: {
                                Text(level.title)
                                    .font(.caption.weight(isSelected ? .semibold : .medium))
                                    .foregroundStyle(isSelected ? Color.white : Color.primary)
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 9)
                            }
                            .liquidGlassSurface(
                                cornerRadius: 12,
                                tint: isSelected ? Color.accentColor : nil,
                                interactive: true
                            )
                        }
                    }
                }
            }
            .padding(12)
            .background(AppTheme.cardSurface(cornerRadius: 16))

            VStack(spacing: 10) {
                enhanceSliderRow(
                    title: "Khử mờ đa tầng",
                    value: enhance.deblur,
                    onResetValue: 0.0
                ) { newVal in
                    onUpdate { $0.deblur = newVal }
                }

                enhanceSliderRow(
                    title: "Khử nhiễu nén",
                    value: enhance.artifactDenoise,
                    onResetValue: 0.0
                ) { newVal in
                    onUpdate { $0.artifactDenoise = newVal }
                }

                enhanceSliderRow(
                    title: "Chi tiết vi mô",
                    value: enhance.microContrast,
                    onResetValue: 0.0
                ) { newVal in
                    onUpdate { $0.microContrast = newVal }
                }
            }
            .padding(12)
            .background(AppTheme.cardSurface(cornerRadius: 16))

            VStack(alignment: .leading, spacing: 8) {
                Toggle(isOn: Binding(
                    get: { enhance.upscale2x },
                    set: { enabled in
                        onEditingChanged(true)
                        onUpdate { $0.upscale2x = enabled }
                        onEditingChanged(false)
                    }
                )) {
                    VStack(alignment: .leading, spacing: 3) {
                        Label("Tăng độ phân giải 2x khi xuất ảnh", systemImage: "arrow.up.left.and.arrow.down.right")
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(.primary)
                        Text(resolutionSummary)
                            .font(.caption)
                            .foregroundStyle(enhance.upscale2x ? Color.accentColor : Color.secondary)
                    }
                }
                .tint(Color.accentColor)

                Text("Hữu ích cho ảnh mờ hoặc độ phân giải thấp tải từ mạng xã hội (giới hạn tối đa 4096 px để đảm bảo an toàn bộ nhớ).")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(12)
            .background(AppTheme.cardSurface(cornerRadius: 16))
        }
    }

    private var resolutionSummary: String {
        guard let originalSize, originalSize.width > 0, originalSize.height > 0 else {
            return enhance.upscale2x ? "Xuất ảnh với kích thước tối đa gấp đôi" : "Giữ nguyên độ phân giải gốc"
        }
        let w = Int(originalSize.width.rounded())
        let h = Int(originalSize.height.rounded())
        if enhance.upscale2x {
            let target = PhotoEditorEngine.targetUpscaledSize(for: originalSize, upscale2x: true)
            let tw = Int(target.width.rounded())
            let th = Int(target.height.rounded())
            return "\(w) x \(h) px -> \(tw) x \(th) px"
        }
        return "Giữ nguyên: \(w) x \(h) px"
    }

    private func enhanceSliderRow(
        title: String,
        value: Double,
        onResetValue: Double,
        onChange: @escaping (Double) -> Void
    ) -> some View {
        VStack(spacing: 3) {
            HStack {
                Text(title)
                    .font(.caption.weight(.medium))
                    .foregroundStyle(.secondary)
                Spacer()
                Text("\(Int((value * 100).rounded()))")
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(value > 0.005 ? Color.accentColor : Color.primary)
            }
            Slider(
                value: Binding(get: { value }, set: onChange),
                in: 0.0...1.0,
                onEditingChanged: onEditingChanged
            )
            .tint(Color.accentColor)
            .onTapGesture(count: 2) {
                onEditingChanged(true)
                onChange(onResetValue)
                onEditingChanged(false)
            }
        }
    }
}

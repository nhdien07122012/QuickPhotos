import SwiftUI

struct SkinRetouchPanelView: View {
    let skin: SkinRetouchParameters
    let isPreparingMasks: Bool
    let detectedFaceCount: Int
    let onEditingChanged: (Bool) -> Void
    let onUpdate: ((inout SkinRetouchParameters) -> Void, String, Double) -> Void
    let onToggleProtectEyesAndLips: (Bool) -> Void
    let onReset: () -> Void

    var body: some View {
        VStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Label("Làm đẹp da chủ thể", systemImage: "face.smiling")
                        .font(.subheadline.weight(.semibold))
                    Spacer()
                    Button("Đặt lại") {
                        onReset()
                    }
                    .font(.caption.weight(.medium))
                    .disabled(!skin.isActive)
                }

                if isPreparingMasks {
                    HStack(spacing: 8) {
                        ProgressView()
                            .controlSize(.small)
                        Text("Đang nhận diện vùng da và khuôn mặt...")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                } else if detectedFaceCount > 0 && skin.protectEyesAndLips {
                    Label(
                        "Đã bảo vệ mắt, chân mày & môi (\(detectedFaceCount) khuôn mặt)",
                        systemImage: "checkmark.shield"
                    )
                    .font(.caption)
                    .foregroundStyle(.green)
                } else {
                    Label(
                        "Tự động nhận diện vùng da chủ thể, không ảnh hưởng nền và trang phục.",
                        systemImage: "sparkles"
                    )
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding(12)
            .background(AppTheme.cardSurface(cornerRadius: 16))

            VStack(spacing: 12) {
                skinSliderRow(
                    title: "Mịn da",
                    symbol: "sparkle",
                    value: skin.smoothness,
                    onChange: { newValue in
                        onUpdate({ $0.smoothness = newValue }, "MỊN DA", newValue)
                    },
                    onReset: {
                        onUpdate({ $0.smoothness = 0.0 }, "MỊN DA", 0.0)
                    }
                )

                skinSliderRow(
                    title: "Trắng sáng da",
                    symbol: "sun.max",
                    value: skin.whitening,
                    onChange: { newValue in
                        onUpdate({ $0.whitening = newValue }, "TRẮNG SÁNG DA", newValue)
                    },
                    onReset: {
                        onUpdate({ $0.whitening = 0.0 }, "TRẮNG SÁNG DA", 0.0)
                    }
                )

                skinSliderRow(
                    title: "Sắc da hồng hào",
                    symbol: "drop.halffull",
                    value: skin.rosy,
                    onChange: { newValue in
                        onUpdate({ $0.rosy = newValue }, "SẮC DA HỒNG HÀO", newValue)
                    },
                    onReset: {
                        onUpdate({ $0.rosy = 0.0 }, "SẮC DA HỒNG HÀO", 0.0)
                    }
                )

                Divider()

                Toggle(
                    isOn: Binding(
                        get: { skin.protectEyesAndLips },
                        set: { onToggleProtectEyesAndLips($0) }
                    )
                ) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Bảo vệ mắt & môi")
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(.primary)
                        Text("Giữ mắt, chân mày và môi luôn sắc nét")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                .tint(Color.accentColor)
            }
            .padding(12)
            .background(AppTheme.cardSurface(cornerRadius: 16))
        }
    }

    private func skinSliderRow(
        title: String,
        symbol: String,
        value: Double,
        onChange: @escaping (Double) -> Void,
        onReset: @escaping () -> Void
    ) -> some View {
        VStack(spacing: 4) {
            HStack {
                Label(title, systemImage: symbol)
                    .font(.caption.weight(.medium))
                    .foregroundStyle(.secondary)
                Spacer()
                Text("\(Int((value * 100).rounded()))")
                    .font(.caption.weight(.semibold).monospacedDigit())
                    .foregroundStyle(.primary)
            }
            .contentShape(Rectangle())
            .onTapGesture(count: 2) {
                onEditingChanged(true)
                onReset()
                onEditingChanged(false)
            }

            Slider(
                value: Binding(get: { value }, set: onChange),
                in: 0.0...1.0,
                onEditingChanged: onEditingChanged
            )
            .tint(Color.accentColor)
        }
    }
}

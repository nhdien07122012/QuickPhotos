import SwiftUI

struct BackgroundPanelView: View {
    let background: BackgroundEditParameters
    let isGeneratingMask: Bool
    let errorMessage: String?
    let onSelectMode: (BackgroundMode) -> Void
    let onEditingChanged: (Bool) -> Void
    let onUpdate: ((inout BackgroundEditParameters) -> Void) -> Void
    let onReset: () -> Void

    var body: some View {
        VStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Label("Xử lý phông nền", systemImage: "person.and.background.dotted")
                        .font(.subheadline.weight(.semibold))
                    Spacer()
                    Button("Đặt lại nền") {
                        onReset()
                    }
                    .font(.caption.weight(.medium))
                    .disabled(background.isIdentity)
                }

                LiquidGlassGroup(spacing: 8) {
                    HStack(spacing: 8) {
                        ForEach(BackgroundMode.allCases) { mode in
                            let isSelected = background.mode == mode
                            Button {
                                onSelectMode(mode)
                            } label: {
                                VStack(spacing: 5) {
                                    Image(systemName: mode.symbolName)
                                        .font(.system(size: 16, weight: .medium))
                                    Text(mode.title)
                                        .font(.caption2.weight(isSelected ? .semibold : .medium))
                                        .lineLimit(1)
                                }
                                .foregroundStyle(isSelected ? Color.white : Color.primary)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 9)
                            }
                            .liquidGlassSurface(
                                cornerRadius: 14,
                                tint: isSelected ? Color.accentColor : nil,
                                interactive: true
                            )
                        }
                    }
                }

                if isGeneratingMask {
                    HStack(spacing: 8) {
                        ProgressView()
                            .controlSize(.small)
                        Text("Đang nhận diện chủ thể bằng AI...")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    .padding(.top, 2)
                }

                if let errorMessage {
                    Label(errorMessage, systemImage: "exclamationmark.triangle")
                        .font(.caption)
                        .foregroundStyle(.red)
                }
            }
            .padding(12)
            .background(AppTheme.cardSurface(cornerRadius: 16))

            if background.mode == .blur {
                VStack(spacing: 10) {
                    sliderRow(
                        title: "Độ mờ phông",
                        value: background.blurRadius,
                        range: 0.0...1.0,
                        isPercentage: true
                    ) { newVal in
                        onUpdate { $0.blurRadius = newVal }
                    }

                    sliderRow(
                        title: "Độ sáng nền",
                        value: background.backgroundExposure,
                        range: -1.5...0.5,
                        isPercentage: true
                    ) { newVal in
                        onUpdate { $0.backgroundExposure = newVal }
                    }

                    sliderRow(
                        title: "Màu sắc nền",
                        value: background.backgroundSaturation,
                        range: -1.0...0.5,
                        isPercentage: true
                    ) { newVal in
                        onUpdate { $0.backgroundSaturation = newVal }
                    }

                    sliderRow(
                        title: "Làm mềm viền",
                        value: background.edgeFeather,
                        range: 0.0...1.0,
                        isPercentage: true
                    ) { newVal in
                        onUpdate { $0.edgeFeather = newVal }
                    }
                }
                .padding(12)
                .background(AppTheme.cardSurface(cornerRadius: 16))
            } else if background.mode == .transparent {
                VStack(alignment: .leading, spacing: 10) {
                    Label(
                        "Đã tách nền trong suốt. Khi nhấn Lưu, hãy chọn định dạng PNG để giữ nguyên nền trong suốt.",
                        systemImage: "info.circle"
                    )
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)

                    sliderRow(
                        title: "Làm mềm viền",
                        value: background.edgeFeather,
                        range: 0.0...1.0,
                        isPercentage: true
                    ) { newVal in
                        onUpdate { $0.edgeFeather = newVal }
                    }
                }
                .padding(12)
                .background(AppTheme.cardSurface(cornerRadius: 16))
            } else if background.mode == .solidColor {
                VStack(alignment: .leading, spacing: 12) {
                    HStack {
                        Text("Màu nền thay thế")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.secondary)
                        Spacer()
                        ColorPicker(
                            "Tự chọn",
                            selection: Binding(
                                get: { background.solidColor.swiftUIColor },
                                set: { color in
                                    onUpdate { $0.solidColor = RGBAColor(color: color) }
                                }
                            ),
                            supportsOpacity: false
                        )
                        .labelsHidden()
                    }

                    HStack(spacing: 10) {
                        ForEach(RGBAColor.presets, id: \.name) { item in
                            let isSelected = background.solidColor == item.color
                            Button {
                                onUpdate { $0.solidColor = item.color }
                            } label: {
                                VStack(spacing: 4) {
                                    Circle()
                                        .fill(item.color.swiftUIColor)
                                        .frame(width: 28, height: 28)
                                        .overlay {
                                            Circle()
                                                .strokeBorder(
                                                    isSelected ? Color.accentColor : AppTheme.cardBorder,
                                                    lineWidth: isSelected ? 2.4 : 1.0
                                                )
                                        }
                                    Text(item.name)
                                        .font(.caption2.weight(isSelected ? .semibold : .regular))
                                        .foregroundStyle(isSelected ? Color.accentColor : Color.secondary)
                                }
                                .frame(maxWidth: .infinity)
                            }
                            .buttonStyle(.plain)
                        }
                    }

                    sliderRow(
                        title: "Làm mềm viền",
                        value: background.edgeFeather,
                        range: 0.0...1.0,
                        isPercentage: true
                    ) { newVal in
                        onUpdate { $0.edgeFeather = newVal }
                    }
                }
                .padding(12)
                .background(AppTheme.cardSurface(cornerRadius: 16))
            }
        }
    }

    private func sliderRow(
        title: String,
        value: Double,
        range: ClosedRange<Double>,
        isPercentage: Bool,
        onChange: @escaping (Double) -> Void
    ) -> some View {
        VStack(spacing: 3) {
            HStack {
                Text(title)
                    .font(.caption.weight(.medium))
                    .foregroundStyle(.secondary)
                Spacer()
                Text(isPercentage ? "\(Int((value * 100).rounded()))" : String(format: "%.2f", value))
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.primary)
            }
            Slider(
                value: Binding(get: { value }, set: onChange),
                in: range,
                onEditingChanged: onEditingChanged
            )
            .tint(Color.accentColor)
        }
    }
}

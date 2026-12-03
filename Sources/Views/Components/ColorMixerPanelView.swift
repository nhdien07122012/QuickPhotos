import SwiftUI

struct ColorMixerPanelView: View {
    @Binding var selectedChannel: HSLColorChannel
    let hslMix: HSLColorMix
    let colorGrading: ColorGradingParameters
    let onEditingChanged: (Bool) -> Void
    let onUpdateHSL: (HSLColorChannel, Double?, Double?, Double?) -> Void
    let onResetHSLChannel: (HSLColorChannel) -> Void
    let onUpdateColorGrading: ((inout ColorGradingParameters) -> Void) -> Void
    let onResetColorGrading: () -> Void

    var body: some View {
        VStack(spacing: 14) {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Label("Trộn màu HSL", systemImage: "swatchpalette")
                        .font(.subheadline.weight(.semibold))
                    Spacer()
                    Button("Đặt lại kênh") {
                        onResetHSLChannel(selectedChannel)
                    }
                    .font(.caption.weight(.medium))
                    .disabled(hslMix[selectedChannel].isIdentity)
                }

                HStack(spacing: 8) {
                    ForEach(HSLColorChannel.allCases) { channel in
                        let isSelected = selectedChannel == channel
                        let hasEdit = !hslMix[channel].isIdentity
                        Button {
                            selectedChannel = channel
                        } label: {
                            VStack(spacing: 4) {
                                Circle()
                                    .fill(channel.displayColor)
                                    .frame(width: 22, height: 22)
                                    .overlay {
                                        if isSelected {
                                            Circle()
                                                .stroke(Color.white, lineWidth: 2)
                                                .padding(-3)
                                        }
                                    }
                                Text(channel.title)
                                    .font(.caption2.weight(isSelected ? .semibold : .regular))
                                    .foregroundStyle(isSelected ? .primary : (hasEdit ? Color.accentColor : .secondary))
                            }
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 6)
                            .background {
                                if isSelected {
                                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                                        .fill(Color.white.opacity(0.10))
                                }
                            }
                        }
                        .buttonStyle(.plain)
                    }
                }

                let adj = hslMix[selectedChannel]
                inlineSlider(
                    title: "Sắc độ",
                    value: adj.hue,
                    range: -1.0...1.0
                ) { newVal in
                    onUpdateHSL(selectedChannel, newVal, nil, nil)
                }

                inlineSlider(
                    title: "Bão hòa màu",
                    value: adj.saturation,
                    range: -1.0...1.0
                ) { newVal in
                    onUpdateHSL(selectedChannel, nil, newVal, nil)
                }

                inlineSlider(
                    title: "Độ sáng màu",
                    value: adj.luminance,
                    range: -1.0...1.0
                ) { newVal in
                    onUpdateHSL(selectedChannel, nil, nil, newVal)
                }
            }
            .padding(12)
            .background(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(Color(white: 0.12).opacity(0.92))
                    .overlay {
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .strokeBorder(Color.white.opacity(0.08), lineWidth: 0.8)
                    }
            )

            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Label("Phân màu", systemImage: "circle.grid.2x2")
                        .font(.subheadline.weight(.semibold))
                    Spacer()
                    Button("Đặt lại phân màu") {
                        onResetColorGrading()
                    }
                    .font(.caption.weight(.medium))
                    .disabled(colorGrading.isIdentity)
                }

                inlineSlider(
                    title: "Màu vùng tối (Sắc độ)",
                    value: colorGrading.shadowHue,
                    range: 0.0...360.0,
                    isDegrees: true
                ) { deg in
                    onUpdateColorGrading { $0.shadowHue = deg }
                }

                inlineSlider(
                    title: "Độ đậm vùng tối",
                    value: colorGrading.shadowSaturation,
                    range: 0.0...1.0
                ) { sat in
                    onUpdateColorGrading { $0.shadowSaturation = sat }
                }

                inlineSlider(
                    title: "Màu vùng sáng (Sắc độ)",
                    value: colorGrading.highlightHue,
                    range: 0.0...360.0,
                    isDegrees: true
                ) { deg in
                    onUpdateColorGrading { $0.highlightHue = deg }
                }

                inlineSlider(
                    title: "Độ đậm vùng sáng",
                    value: colorGrading.highlightSaturation,
                    range: 0.0...1.0
                ) { sat in
                    onUpdateColorGrading { $0.highlightSaturation = sat }
                }

                inlineSlider(
                    title: "Cân bằng sáng tối",
                    value: colorGrading.balance,
                    range: -1.0...1.0
                ) { bal in
                    onUpdateColorGrading { $0.balance = bal }
                }
            }
            .padding(12)
            .background(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(Color(white: 0.12).opacity(0.92))
                    .overlay {
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .strokeBorder(Color.white.opacity(0.08), lineWidth: 0.8)
                    }
            )
        }
    }

    private func inlineSlider(
        title: String,
        value: Double,
        range: ClosedRange<Double>,
        isDegrees: Bool = false,
        onChange: @escaping (Double) -> Void
    ) -> some View {
        VStack(spacing: 3) {
            HStack {
                Text(title)
                    .font(.caption.weight(.medium))
                    .foregroundStyle(.secondary)
                Spacer()
                Text(isDegrees ? "\(Int(value.rounded()))°" : "\(Int((value * 100).rounded()))")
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

import SwiftUI

struct AdjustmentSliderRow: View {
    let control: AdjustmentControl
    let value: Double
    let onEditingChanged: (Bool) -> Void
    let onValueChanged: (Double) -> Void
    let onReset: () -> Void

    private var isModified: Bool {
        abs(value - control.defaultValue) > 0.005
    }

    private var formattedValue: String {
        let scaled = Int((value * 100).rounded())
        if scaled > 0 {
            return "+\(scaled)"
        }
        return "\(scaled)"
    }

    var body: some View {
        VStack(spacing: 6) {
            HStack(spacing: 10) {
                Image(systemName: control.symbolName)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(isModified ? Color.accentColor : Color.secondary)
                    .frame(width: 18)

                Text(control.title)
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(.primary)

                Spacer()

                Text(formattedValue)
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(isModified ? Color.accentColor : Color.secondary)
                    .frame(minWidth: 38, alignment: .trailing)

                Button(action: onReset) {
                    Image(systemName: "arrow.counterclockwise")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(isModified ? Color.primary : Color.clear)
                        .frame(width: 24, height: 24)
                }
                .buttonStyle(.plain)
                .disabled(!isModified)
                .accessibilityLabel("Đặt lại \(control.title)")
            }

            Slider(
                value: Binding(
                    get: { value },
                    set: { onValueChanged($0) }
                ),
                in: control.range,
                onEditingChanged: onEditingChanged
            )
            .tint(isModified ? Color.accentColor : Color(white: 0.48))
            .onTapGesture(count: 2) {
                onReset()
            }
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

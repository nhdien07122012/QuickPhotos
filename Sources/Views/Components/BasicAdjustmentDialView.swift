import SwiftUI

/// Bố cục điều chỉnh cơ bản kiểu ứng dụng Ảnh mặc định iPhone: hàng vòng tròn biểu tượng + thước chia vạch ngang.
struct BasicAdjustmentDialView: View {
    @Binding var selectedControl: AdjustmentControl
    let parameters: EditParameters
    var isAIUpscaleApplied: Bool = false
    var isRunningAIUpscale: Bool = false
    let onAutoEnhance: () -> Void
    var onQuickAIUpscale: () -> Void = {}
    let onEditingChanged: (Bool) -> Void
    let onValueChanged: (AdjustmentControl, Double) -> Void
    let onResetControl: (AdjustmentControl) -> Void

    var body: some View {
        VStack(spacing: 10) {
            ScrollViewReader { proxy in
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 14) {
                        autoEnhanceCircle
                        quickEnhanceCircle
                        ForEach(AdjustmentControl.basicControls) { control in
                            controlCircle(for: control)
                                .id(control.id)
                                .onTapGesture(count: 2) {
                                    selectedControl = control
                                    onResetControl(control)
                                }
                                .onTapGesture {
                                    withAnimation(.easeOut(duration: 0.16)) {
                                        selectedControl = control
                                        proxy.scrollTo(control.id, anchor: .center)
                                    }
                                }
                        }
                    }
                    .padding(.horizontal, 18)
                    .padding(.vertical, 4)
                }
            }

            RulerScrubberView(
                value: parameters.value(for: selectedControl),
                range: selectedControl.range,
                onEditingChanged: onEditingChanged,
                onValueChanged: { newVal in
                    onValueChanged(selectedControl, newVal)
                },
                onReset: {
                    onResetControl(selectedControl)
                }
            )
            .padding(.horizontal, 12)
        }
    }

    private var autoEnhanceCircle: some View {
        Button(action: onAutoEnhance) {
            VStack(spacing: 5) {
                ZStack {
                    Circle()
                        .fill(AppTheme.dialFill)
                        .frame(width: 50, height: 50)
                    Circle()
                        .strokeBorder(AppTheme.dialBorder, lineWidth: 1.2)
                        .frame(width: 50, height: 50)
                    Image(systemName: "wand.and.stars")
                        .font(.system(size: 18, weight: .medium))
                        .foregroundStyle(.primary)
                }
                Text("Tự động")
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Tự động cân bằng")
    }

    private var quickEnhanceCircle: some View {
        Button(action: onQuickAIUpscale) {
            VStack(spacing: 5) {
                ZStack {
                    Circle()
                        .fill(isAIUpscaleApplied ? Color.accentColor.opacity(0.18) : AppTheme.dialFill)
                        .frame(width: 50, height: 50)
                    Circle()
                        .strokeBorder(
                            isAIUpscaleApplied ? Color.accentColor : AppTheme.dialBorder,
                            lineWidth: isAIUpscaleApplied ? 1.8 : 1.2
                        )
                        .frame(width: 50, height: 50)
                    if isRunningAIUpscale {
                        ProgressView()
                            .controlSize(.small)
                    } else {
                        Image(systemName: "sparkles.rectangle.stack")
                            .font(.system(size: 18, weight: .medium))
                            .foregroundStyle(isAIUpscaleApplied ? Color.accentColor : Color.primary)
                    }
                }
                Text("AI Nét")
                    .font(.system(size: 10, weight: isAIUpscaleApplied ? .semibold : .medium))
                    .foregroundStyle(isAIUpscaleApplied ? Color.accentColor : Color.secondary)
                    .lineLimit(1)
            }
        }
        .buttonStyle(.plain)
        .disabled(isRunningAIUpscale)
        .accessibilityLabel("Tăng chất lượng ảnh bằng AI")
    }

    private func controlCircle(for control: AdjustmentControl) -> some View {
        let val = parameters.value(for: control)
        let isSelected = selectedControl == control
        let isModified = abs(val - control.defaultValue) > 0.005
        let progress = ringProgress(value: val, range: control.range)

        return VStack(spacing: 5) {
            ZStack {
                Circle()
                    .fill(isSelected ? AppTheme.dialSelectedFill : AppTheme.dialFill)
                    .frame(width: 50, height: 50)

                Circle()
                    .strokeBorder(
                        isSelected ? AppTheme.dialSelectedBorder : AppTheme.dialBorder,
                        lineWidth: isSelected ? 1.8 : 1.0
                    )
                    .frame(width: 50, height: 50)

                if isModified {
                    Circle()
                        .trim(from: 0, to: progress)
                        .stroke(
                            val >= 0 ? Color.accentColor : Color.orange,
                            style: StrokeStyle(lineWidth: 2.6, lineCap: .round)
                        )
                        .rotationEffect(.degrees(-90))
                        .frame(width: 48, height: 48)
                }

                if isModified && isSelected {
                    Text(formattedValue(val))
                        .font(.system(size: 12, weight: .bold, design: .rounded).monospacedDigit())
                        .foregroundStyle(.primary)
                } else {
                    Image(systemName: control.symbolName)
                        .font(.system(size: 18, weight: .medium))
                        .foregroundStyle(isSelected ? Color.primary : (isModified ? Color.accentColor : Color.primary.opacity(0.82)))
                }
            }

            Text(control.title)
                .font(.system(size: 10, weight: isSelected ? .semibold : .regular))
                .foregroundStyle(isSelected ? Color.primary : Color.secondary)
                .lineLimit(1)
                .frame(width: 60)
        }
    }

    private func ringProgress(value: Double, range: ClosedRange<Double>) -> CGFloat {
        if range.lowerBound < 0 {
            let maxAbs = max(abs(range.lowerBound), abs(range.upperBound))
            return CGFloat(min(abs(value) / max(maxAbs, 0.0001), 1.0))
        } else {
            return CGFloat(min(max((value - range.lowerBound) / max(range.upperBound - range.lowerBound, 0.0001), 0), 1))
        }
    }

    private func formattedValue(_ val: Double) -> String {
        let scaled = Int((val * 100).rounded())
        return scaled > 0 ? "+\(scaled)" : "\(scaled)"
    }
}

import SwiftUI

struct EnhancePanelView: View {
    @Binding var selectedFactor: AIUpscaleFactor
    let originalSize: CGSize?
    let upscaledSize: CGSize?
    let isApplied: Bool
    let isRunning: Bool
    let progress: Double
    let statusText: String
    let isModelAvailable: Bool
    let onRunAIUpscale: () -> Void
    let onCancel: () -> Void
    let onRevert: () -> Void

    var body: some View {
        VStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 12) {
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 3) {
                        Label("AI Tái tạo điểm ảnh", systemImage: "sparkles.rectangle.stack")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.primary)

                        Text("Real-ESRGAN x4plus · Xử lý ngoại tuyến trên iPhone")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }

                    Spacer()

                    if isApplied && !isRunning {
                        Button("Hoàn nguyên", action: onRevert)
                            .font(.caption.weight(.medium))
                    }
                }

                LiquidGlassGroup(spacing: 8) {
                    HStack(spacing: 8) {
                        ForEach(AIUpscaleFactor.allCases) { factor in
                            let isSelected = selectedFactor == factor
                            Button {
                                selectedFactor = factor
                            } label: {
                                Text(factor.title)
                                    .font(.caption.weight(isSelected ? .semibold : .medium))
                                    .foregroundStyle(isSelected ? Color.white : Color.primary)
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 10)
                            }
                            .liquidGlassSurface(
                                cornerRadius: 12,
                                tint: isSelected ? Color.accentColor : nil,
                                interactive: true
                            )
                            .disabled(isRunning)
                        }
                    }
                }

                HStack {
                    Label("Kích thước dự kiến", systemImage: "arrow.up.left.and.arrow.down.right")
                        .font(.caption.weight(.medium))
                        .foregroundStyle(.secondary)
                    Spacer()
                    Text(expectedResolutionText)
                        .font(.caption.monospacedDigit().weight(.semibold))
                        .foregroundStyle(Color.accentColor)
                }
            }
            .padding(12)
            .background(AppTheme.cardSurface(cornerRadius: 16))

            if !isModelAvailable {
                Label(
                    "Không tìm thấy mô hình AI Real-ESRGAN trong bản dựng này.",
                    systemImage: "exclamationmark.triangle"
                )
                .font(.caption)
                .foregroundStyle(.red)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(12)
                .background(AppTheme.cardSurface(cornerRadius: 16))
            } else if isRunning {
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Text(statusText.isEmpty ? "Đang xử lý AI..." : statusText)
                            .font(.caption.weight(.medium))
                            .foregroundStyle(.primary)
                        Spacer()
                        Text("\(Int((progress * 100).rounded()))%")
                            .font(.caption.monospacedDigit().weight(.semibold))
                            .foregroundStyle(Color.accentColor)
                    }

                    ProgressView(value: progress)
                        .tint(Color.accentColor)

                    Button(role: .destructive, action: onCancel) {
                        Label("Hủy xử lý", systemImage: "xmark.circle")
                            .font(.subheadline.weight(.semibold))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 6)
                    }
                    .liquidGlassButton(prominent: false, tint: .red)
                }
                .padding(12)
                .background(AppTheme.cardSurface(cornerRadius: 16))
            } else {
                VStack(spacing: 10) {
                    if let upscaledSize, isApplied {
                        HStack(spacing: 8) {
                            Image(systemName: "checkmark.seal.fill")
                                .foregroundStyle(.green)
                            Text("Đã nâng cấp thành công lên \(Int(upscaledSize.width.rounded())) x \(Int(upscaledSize.height.rounded())) px. Nhấn giữ ảnh phía trên để so sánh trước/sau.")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }

                    Button(action: onRunAIUpscale) {
                        Label(
                            isApplied ? "Chạy lại AI (\(selectedFactor.shortTitle))" : "Tăng chất lượng bằng AI (\(selectedFactor.shortTitle))",
                            systemImage: "wand.and.sparkles"
                        )
                        .font(.subheadline.weight(.semibold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 8)
                    }
                    .liquidGlassButton(prominent: true, tint: Color.accentColor)

                    Text("Mô hình AI sẽ tự chia nhỏ ảnh thành từng vùng để tái tạo chi tiết và khử mờ/vỡ hạt, giữ nguyên độ nét ở giới hạn tối đa 4096 px.")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(12)
                .background(AppTheme.cardSurface(cornerRadius: 16))
            }
        }
    }

    private var expectedResolutionText: String {
        guard let originalSize, originalSize.width > 0, originalSize.height > 0 else {
            return "Theo tỷ lệ \(selectedFactor.shortTitle)"
        }
        let ow = Int(originalSize.width.rounded())
        let oh = Int(originalSize.height.rounded())
        let target = NeuralUpscalerEngine.targetOutputSize(for: originalSize, factor: selectedFactor)
        let tw = Int(target.width.rounded())
        let th = Int(target.height.rounded())
        return "\(ow)x\(oh) -> \(tw)x\(th) px"
    }
}

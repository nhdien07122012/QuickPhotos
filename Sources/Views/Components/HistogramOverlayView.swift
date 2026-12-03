import SwiftUI

struct HistogramOverlayView: View {
    let data: HistogramData

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 6) {
                Image(systemName: "chart.bar.xaxis")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.secondary)
                Text("Biểu đồ RGB")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.secondary)
                Spacer()
            }

            Canvas { context, size in
                drawChannel(data.red, color: Color.red.opacity(0.55), in: &context, size: size)
                drawChannel(data.green, color: Color.green.opacity(0.55), in: &context, size: size)
                drawChannel(data.blue, color: Color.blue.opacity(0.55), in: &context, size: size)
            }
            .frame(width: 150, height: 52)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .liquidGlassSurface(cornerRadius: 14)
    }

    private func drawChannel(_ bins: [Float], color: Color, in context: inout GraphicsContext, size: CGSize) {
        guard bins.count > 1 else { return }
        var path = Path()
        path.move(to: CGPoint(x: 0, y: size.height))
        let stepX = size.width / CGFloat(bins.count - 1)
        for (idx, value) in bins.enumerated() {
            let x = CGFloat(idx) * stepX
            let y = size.height * (1.0 - CGFloat(min(max(value, 0), 1)))
            path.addLine(to: CGPoint(x: x, y: y))
        }
        path.addLine(to: CGPoint(x: size.width, y: size.height))
        path.closeSubpath()
        context.fill(path, with: .color(color))
    }
}

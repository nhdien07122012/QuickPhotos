import SwiftUI

struct ToneCurvePreviewView: View {
    let parameters: EditParameters

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Image(systemName: "point.bottomleft.forward.to.point.topright.scurvepath")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Color.accentColor)
                Text("Đường cong sắc độ")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.primary)
                Spacer()
                Text("Tối / Giữa / Sáng")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }

            Canvas { context, size in
                let gridColor = Color.white.opacity(0.10)
                for i in 1...3 {
                    let frac = CGFloat(i) / 4.0
                    var vLine = Path()
                    vLine.move(to: CGPoint(x: size.width * frac, y: 0))
                    vLine.addLine(to: CGPoint(x: size.width * frac, y: size.height))
                    context.stroke(vLine, with: .color(gridColor), lineWidth: 0.7)

                    var hLine = Path()
                    hLine.move(to: CGPoint(x: 0, y: size.height * frac))
                    hLine.addLine(to: CGPoint(x: size.width, y: size.height * frac))
                    context.stroke(hLine, with: .color(gridColor), lineWidth: 0.7)
                }

                var diag = Path()
                diag.move(to: CGPoint(x: 0, y: size.height))
                diag.addLine(to: CGPoint(x: size.width, y: 0))
                context.stroke(diag, with: .color(Color.white.opacity(0.18)), style: StrokeStyle(lineWidth: 1, dash: [4, 4]))

                let pts = curvePoints(in: size)
                var curvePath = Path()
                curvePath.move(to: pts[0])
                for i in 1..<pts.count {
                    let prev = pts[i - 1]
                    let curr = pts[i]
                    let midX = (prev.x + curr.x) * 0.5
                    curvePath.addCurve(
                        to: curr,
                        control1: CGPoint(x: midX, y: prev.y),
                        control2: CGPoint(x: midX, y: curr.y)
                    )
                }
                context.stroke(curvePath, with: .color(Color.accentColor), lineWidth: 2.2)

                for pt in pts {
                    let dot = Path(ellipseIn: CGRect(x: pt.x - 3.5, y: pt.y - 3.5, width: 7, height: 7))
                    context.fill(dot, with: .color(.white))
                }
            }
            .frame(height: 82)
            .background(Color.black.opacity(0.28))
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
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

    private func curvePoints(in size: CGSize) -> [CGPoint] {
        let y0 = min(max(parameters.fade * 0.18 + max(0.0, parameters.blacks) * 0.06, 0.0), 0.25)
        let x0 = min(max(parameters.blacks < 0 ? (-parameters.blacks * 0.12) : 0.0, 0.0), 0.18)
        let y4 = min(max(1.0 + min(0.0, parameters.whites) * 0.12, 0.78), 1.0)
        let x4 = min(max(parameters.whites > 0 ? (1.0 - parameters.whites * 0.12) : 1.0, 0.82), 1.0)

        let y1 = min(max(0.25 + parameters.curveShadows * 0.14 + parameters.blacks * 0.08 + parameters.fade * 0.10, y0 + 0.02), 0.55)
        let y2 = min(max(0.50 + parameters.curveMidtones * 0.18, y1 + 0.03), 0.82)
        let y3 = min(max(0.75 + parameters.curveHighlights * 0.14 + parameters.whites * 0.08, y2 + 0.03), y4 - 0.02)

        return [
            CGPoint(x: x0 * size.width, y: (1.0 - y0) * size.height),
            CGPoint(x: 0.25 * size.width, y: (1.0 - y1) * size.height),
            CGPoint(x: 0.50 * size.width, y: (1.0 - y2) * size.height),
            CGPoint(x: 0.75 * size.width, y: (1.0 - y3) * size.height),
            CGPoint(x: x4 * size.width, y: (1.0 - y4) * size.height)
        ]
    }
}

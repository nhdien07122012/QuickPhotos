import SwiftUI
import UIKit

/// Thước chia vạch dọc kéo ngang theo chuẩn điều chỉnh ảnh mặc định của iPhone.
struct RulerScrubberView: View {
    let value: Double
    let range: ClosedRange<Double>
    let onEditingChanged: (Bool) -> Void
    let onValueChanged: (Double) -> Void
    let onReset: () -> Void

    @State private var dragStartValue: Double?
    @State private var hitZeroTick = false

    private let tickSpacing: CGFloat = 9.0
    private let spanHalfWidth: CGFloat = 140.0

    var body: some View {
        GeometryReader { geometry in
            let midX = geometry.size.width * 0.5
            let normalized = normalizedRatio(for: value)
            let shiftX = -normalized * spanHalfWidth

            ZStack {
                Canvas { context, size in
                    let centerY = size.height * 0.5
                    let totalTicks = 30
                    let zeroIndex = totalTicks / 2

                    for idx in 0...totalTicks {
                        let offsetFromCenter = CGFloat(idx - zeroIndex) * tickSpacing + shiftX
                        let x = midX + offsetFromCenter
                        if x < 0 || x > size.width { continue }

                        let distFraction = min(abs(x - midX) / max(midX, 1), 1.0)
                        let alpha = max(0.12, 0.72 * (1.0 - distFraction * 0.85))
                        let isZero = idx == zeroIndex
                        let isMajor = idx % 5 == 0
                        let tickHeight: CGFloat = isZero ? 20 : (isMajor ? 14 : 9)
                        let tickWidth: CGFloat = isZero ? 1.8 : 1.1

                        var line = Path()
                        line.move(to: CGPoint(x: x, y: centerY - tickHeight * 0.5))
                        line.addLine(to: CGPoint(x: x, y: centerY + tickHeight * 0.5))

                        let color: Color = isZero ? Color.accentColor.opacity(alpha + 0.15) : Color.primary.opacity(alpha)
                        context.stroke(line, with: .color(color), lineWidth: tickWidth)
                    }
                }

                // Kim chỉ định vị trí trung tâm cố định
                Capsule()
                    .fill(abs(value) > 0.005 ? Color.accentColor : Color.primary)
                    .frame(width: 2.2, height: 28)
            }
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 2)
                    .onChanged { gesture in
                        if dragStartValue == nil {
                            dragStartValue = value
                            hitZeroTick = abs(value) < 0.01
                            onEditingChanged(true)
                        }
                        guard let start = dragStartValue else { return }
                        let span = range.upperBound - range.lowerBound
                        let sensitivity: CGFloat = spanHalfWidth * 2.0
                        let deltaRatio = -gesture.translation.width / sensitivity
                        var next = start + Double(deltaRatio) * span
                        next = min(max(next, range.lowerBound), range.upperBound)

                        if range.lowerBound < 0 && abs(next) < span * 0.018 {
                            next = 0.0
                            if !hitZeroTick {
                                UISelectionFeedbackGenerator().selectionChanged()
                                hitZeroTick = true
                            }
                        } else {
                            hitZeroTick = false
                        }

                        onValueChanged(next)
                    }
                    .onEnded { _ in
                        dragStartValue = nil
                        hitZeroTick = false
                        onEditingChanged(false)
                    }
            )
            .onTapGesture(count: 2) {
                UISelectionFeedbackGenerator().selectionChanged()
                onReset()
            }
        }
        .frame(height: 38)
    }

    private func normalizedRatio(for val: Double) -> CGFloat {
        if range.lowerBound < 0 {
            let maxAbs = max(abs(range.lowerBound), abs(range.upperBound))
            return CGFloat(val / max(maxAbs, 0.0001))
        } else {
            let mid = (range.lowerBound + range.upperBound) * 0.5
            let half = (range.upperBound - range.lowerBound) * 0.5
            return CGFloat((val - mid) / max(half, 0.0001))
        }
    }
}

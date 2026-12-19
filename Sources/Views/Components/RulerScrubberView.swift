import SwiftUI
import UIKit

@MainActor
private final class ScrubberHaptics {
    private let selection = UISelectionFeedbackGenerator()
    private let tick = UIImpactFeedbackGenerator(style: .light)

    func prepare() {
        selection.prepare()
        tick.prepare()
    }

    func snapDefault() {
        selection.selectionChanged()
        selection.prepare()
    }

    func notchTick() {
        tick.impactOccurred(intensity: 0.42)
        tick.prepare()
    }
}

/// Thước chia vạch dọc kéo ngang theo chuẩn điều chỉnh ảnh mặc định của iPhone.
struct RulerScrubberView: View {
    let value: Double
    let range: ClosedRange<Double>
    var defaultValue: Double = 0.0
    let onEditingChanged: (Bool) -> Void
    let onValueChanged: (Double) -> Void
    let onReset: () -> Void

    @State private var dragStartValue: Double?
    @State private var hitDefaultTick = false
    @State private var lastNotchIndex: Int?
    @State private var haptics = ScrubberHaptics()

    private let tickSpacing: CGFloat = 8.0
    private let spanHalfWidth: CGFloat = 152.0
    private let totalTicks = 40

    private var isModified: Bool {
        abs(value - defaultValue) > 0.005
    }

    var body: some View {
        GeometryReader { geometry in
            let midX = geometry.size.width * 0.5
            let normalized = normalizedRatio(for: value)
            let shiftX = -normalized * spanHalfWidth
            let defaultNorm = normalizedRatio(for: defaultValue)
            let defaultX = midX + defaultNorm * spanHalfWidth + shiftX

            ZStack {
                Canvas { context, size in
                    let centerY = size.height * 0.5
                    let halfTicks = totalTicks / 2

                    // Thanh dẫn nổi bật từ vị trí mặc định tới kim trung tâm
                    if abs(value - defaultValue) > 0.005 {
                        let startX = min(max(defaultX, 0), size.width)
                        let endX = midX
                        var bar = Path()
                        bar.move(to: CGPoint(x: min(startX, endX), y: centerY))
                        bar.addLine(to: CGPoint(x: max(startX, endX), y: centerY))
                        let barColor: Color = value >= defaultValue ? Color.accentColor : Color.orange
                        context.stroke(bar, with: .color(barColor.opacity(0.45)), style: StrokeStyle(lineWidth: 2.4, lineCap: .round))
                    }

                    for idx in 0...totalTicks {
                        let offsetFromCenter = CGFloat(idx - halfTicks) * tickSpacing + shiftX
                        let x = midX + offsetFromCenter
                        if x < 0 || x > size.width { continue }

                        let distFraction = min(abs(x - midX) / max(midX, 1), 1.0)
                        let alpha = max(0.08, 0.78 * pow(1.0 - distFraction, 1.35))
                        let isCenterTick = idx == halfTicks
                        let isMajor = idx % 5 == 0
                        let tickHeight: CGFloat = isCenterTick ? 20 : (isMajor ? 14 : 9)
                        let tickWidth: CGFloat = isCenterTick ? 1.8 : 1.05

                        var line = Path()
                        line.move(to: CGPoint(x: x, y: centerY - tickHeight * 0.5))
                        line.addLine(to: CGPoint(x: x, y: centerY + tickHeight * 0.5))

                        let color: Color = isCenterTick
                            ? Color.accentColor.opacity(min(alpha + 0.18, 1.0))
                            : Color.primary.opacity(alpha)
                        context.stroke(line, with: .color(color), lineWidth: tickWidth)
                    }
                }

                // Kim chỉ định vị trí trung tâm cố định
                Capsule()
                    .fill(isModified ? Color.accentColor : Color.primary)
                    .frame(width: 2.4, height: 28)
            }
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 1)
                    .onChanged { gesture in
                        if dragStartValue == nil {
                            dragStartValue = value
                            hitDefaultTick = abs(value - defaultValue) < 0.01
                            lastNotchIndex = notchIndex(for: value)
                            haptics.prepare()
                            onEditingChanged(true)
                        }
                        guard let start = dragStartValue else { return }
                        let span = range.upperBound - range.lowerBound
                        let sensitivity: CGFloat = spanHalfWidth * 2.0
                        let deltaRatio = -gesture.translation.width / sensitivity
                        var next = start + Double(deltaRatio) * span
                        next = min(max(next, range.lowerBound), range.upperBound)

                        if abs(next - defaultValue) < span * 0.016 {
                            next = defaultValue
                            if !hitDefaultTick {
                                haptics.snapDefault()
                                hitDefaultTick = true
                            }
                        } else {
                            hitDefaultTick = false
                            let notch = notchIndex(for: next)
                            if let prev = lastNotchIndex, prev != notch {
                                haptics.notchTick()
                            }
                            lastNotchIndex = notch
                        }

                        onValueChanged(next)
                    }
                    .onEnded { _ in
                        dragStartValue = nil
                        hitDefaultTick = false
                        lastNotchIndex = nil
                        onEditingChanged(false)
                    }
            )
            .onTapGesture(count: 2) {
                haptics.snapDefault()
                onReset()
            }
        }
        .frame(height: 38)
    }

    private func notchIndex(for val: Double) -> Int {
        let span = max(range.upperBound - range.lowerBound, 0.0001)
        let ratio = (val - range.lowerBound) / span
        return Int((ratio * Double(totalTicks)).rounded())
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

import CoreImage
import Metal
import SwiftUI

struct ZoomableImageCanvas: View {
    let image: UIImage?
    var liveCIImage: CIImage? = nil
    let isLoading: Bool
    var showTransparencyGrid: Bool = false
    @Binding var isComparingOriginal: Bool

    @State private var scale: CGFloat = 1.0
    @State private var lastScale: CGFloat = 1.0
    @State private var offset: CGSize = .zero
    @State private var lastOffset: CGSize = .zero

    private var hasContent: Bool {
        liveCIImage != nil || image != nil
    }

    private var useMetalPreview: Bool {
        liveCIImage != nil && MTLCreateSystemDefaultDevice() != nil
    }

    var body: some View {
        GeometryReader { geometry in
            ZStack {
                AppTheme.canvasBackground

                if showTransparencyGrid && hasContent {
                    TransparencyCheckerboardView()
                }

                if hasContent {
                    Group {
                        if useMetalPreview {
                            MetalImagePreviewView(ciImage: liveCIImage)
                        } else if let image {
                            Image(uiImage: image)
                                .resizable()
                                .scaledToFit()
                        }
                    }
                    .frame(width: geometry.size.width, height: geometry.size.height)
                    .scaleEffect(scale)
                    .offset(offset)
                    .contentShape(Rectangle())
                    .gesture(
                        MagnifyGesture()
                            .onChanged { value in
                                let next = lastScale * value.magnification
                                scale = min(max(next, 1.0), 5.0)
                            }
                            .onEnded { _ in
                                lastScale = scale
                                if scale <= 1.01 {
                                    withAnimation(.easeOut(duration: 0.18)) {
                                        resetTransform()
                                    }
                                }
                            }
                    )
                    .simultaneousGesture(
                        DragGesture(minimumDistance: 6)
                            .onChanged { value in
                                guard scale > 1.01 else { return }
                                offset = CGSize(
                                    width: lastOffset.width + value.translation.width,
                                    height: lastOffset.height + value.translation.height
                                )
                            }
                            .onEnded { _ in
                                if scale > 1.01 {
                                    lastOffset = offset
                                }
                            }
                    )
                    .onTapGesture(count: 2) {
                        withAnimation(.easeOut(duration: 0.2)) {
                            resetTransform()
                        }
                    }
                    .onLongPressGesture(minimumDuration: 0.14, pressing: { pressing in
                        isComparingOriginal = pressing
                    }, perform: {})
                }

                if hasContent {
                    VStack {
                        HStack {
                            if isComparingOriginal {
                                Label("Ảnh gốc", systemImage: "eye.fill")
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(.primary)
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 6)
                                    .liquidGlassCapsule()
                            } else if scale > 1.05 {
                                Text(String(format: "%.1fx", scale))
                                    .font(.caption2.monospacedDigit().weight(.semibold))
                                    .foregroundStyle(.primary)
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 5)
                                    .liquidGlassCapsule()
                            }
                            Spacer()
                        }
                        .padding(12)

                        Spacer()

                        HStack {
                            Spacer()
                            Image(systemName: isComparingOriginal ? "eye.fill" : "eye")
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundStyle(isComparingOriginal ? Color.accentColor : Color.primary)
                                .frame(width: 34, height: 34)
                                .liquidGlassCircle(tint: isComparingOriginal ? Color.accentColor : nil, interactive: true)
                                .contentShape(Circle())
                                .onLongPressGesture(minimumDuration: 0.01, pressing: { pressing in
                                    isComparingOriginal = pressing
                                }, perform: {})
                                .accessibilityLabel("Nhấn giữ để so sánh ảnh gốc")
                        }
                        .padding(12)
                    }
                }

                if isLoading {
                    ProgressView("Đang tải ảnh...")
                        .padding(16)
                        .liquidGlassSurface(cornerRadius: 16)
                }
            }
        }
        .clipped()
    }

    private func resetTransform() {
        scale = 1.0
        lastScale = 1.0
        offset = .zero
        lastOffset = .zero
    }
}

private struct TransparencyCheckerboardView: View {
    var body: some View {
        Canvas { context, size in
            let cellSize: CGFloat = 14
            let rows = Int(ceil(size.height / cellSize))
            let cols = Int(ceil(size.width / cellSize))
            let altColor = Color.primary.opacity(0.08)

            for r in 0..<rows {
                for c in 0..<cols where (r + c).isMultiple(of: 2) {
                    let rect = CGRect(
                        x: CGFloat(c) * cellSize,
                        y: CGFloat(r) * cellSize,
                        width: cellSize,
                        height: cellSize
                    )
                    context.fill(Path(rect), with: .color(altColor))
                }
            }
        }
    }
}
